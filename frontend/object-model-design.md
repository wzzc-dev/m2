# 对象模型与运行时接入设计（Array[Int] / String 最小子集）

状态：已实现并端到端验收（见 `verify_cross.sh`）；本文记录调研结论与取舍，
后续扩展对象模型时以此为基线。

## 1. 调研结论

### 1.1 上游 `moonbitlang/moonbit-native-runtime`（Apache-2.0，只读参考）

通过 `gh api repos/moonbitlang/moonbit-native-runtime/tarball` 拉取到
`/tmp/native-runtime-ref`（`github.com:443` 直连超时，`gh api` 可用）。
关键事实：

- **对象头** `struct moonbit_object { int32_t rc; uint32_t meta; }`
  （`include/moonbit.h:83`）。`rc` 低 5 位被“偷用”：bits 0..1 是
  `moonbit_block_kind`（`REGULAR=0` / `VAL_ARRAY=1` / `REF_ARRAY=2` /
  `REF_VALTYPE_ARRAY=3`），bits 2..3 是循环回收状态（cycle status），
  bit 4 是 in-root 标志，bits 5..31 是有符号 27 位引用计数（`count << 5`，
  全 1 为 static/immortal，解码为 -1）。`meta` 对数组就是元素个数
  `len`（`Moonbit_array_length`），对 regular 对象是
  `[layout_class:2][layout_index:22][tag:8]`。
- 指针约定：对象指针指向 `header + 1`，即 `Moonbit_object_header(obj)`
  是 `obj - 1`。分配函数返回 payload 指针。
- `moonbit_malloc(size)`（`runtime.c:144`）：`malloc(sizeof(header) + size)`，
  初始化 `rc` 为动态 kind（count=1）。
- `moonbit_malloc_array(kind, elem_size_shift, len)`（`runtime.c:1058`）：
  同上，`meta = len`，容量按 `elem_size_shift` 字节对齐（小元素补 1）。
- `moonbit_incref` / `moonbit_decref`（`runtime.c:586,595`）：raw rc
  直接比较阈值（count 0 → raw < 32；count 1 → 32..63；shared → >= 64；
  static → 负数跳过）；decref 到 0 调 `moonbit_drop_object`，按 kind
  递归释放子引用后 `free` 头部。
- 循环回收：trial deletion。decref 到 1 时 `moonbit_possible_root`
  把对象登记进 possible-root buffer，分配时（系统 allocator 构建）轮询
  `moonbit_cycle_collection_threshold()` 触发 `moonbit_collect_cycles()`；
  `moonbit_flush_cycles()` 在 `main` 末尾调用。无 GC 堆，无 mark/sweep：
  引用计数 + 循环试删。
- 原生 API 签名（`include/moonbit.h`）：

  ```c
  void *moonbit_malloc(size_t);
  void moonbit_incref(void *); void moonbit_decref(void *);
  moonbit_string_t  moonbit_make_string(int32_t size, uint16_t value);
  moonbit_string_t  moonbit_make_string_raw(int32_t len);   // uint16_t*
  moonbit_string_t  moonbit_add_string(moonbit_string_t, moonbit_string_t);
  moonbit_bytes_t   moonbit_make_bytes(int32_t size, int init);
  int32_t *moonbit_make_int32_array(int32_t len, int32_t value);
  int32_t *moonbit_make_int32_array_raw(int32_t len);
  void **moonbit_make_ref_array(int32_t len, void *value);
  ```

  String 是 `uint16_t*`（UTF-16 码元），VAL_ARRAY，末尾补 0 码元；
  `length()` 读头部的 `meta`，不是扫 0 终止符。空数组有 static 单例
  （`moonbit_empty_int32_array` 等，rc 为 static 哨兵）。

### 1.2 MiniMoonbit2025（`/tmp/minimoonbit-ref`）

- `runtime.c` 的对象模型与上游**不同**：`IntArray { length, capacity,
  int32_t *data }` 结构体 + 独立数据缓冲，`moonbit_malloc` 就是
  `malloc`，无引用计数、无 GC；`get_array_length` 直接读结构体首字段；
  `array_int_get/put`、`make_int_array` 等为内建函数（`codegen/builtin_func.mbt`
  注册签名，`codegen/expr.mbt` 以 `createCall` 调用）。
- 结论：MiniMoonbit 的两缓冲模型适合“无 GC、纯 C 内建”实验，但与
  MoonBit 真实 ABI 不兼容（没有头、没有 rc、长度位置不同）。本前端
  要接入真实运行时语义，应复用上游的**单头 + payload 连续**布局，
  而不是 MiniMoonbit 的结构体模型。

### 1.3 MoonMIR / MoonLLVM 约定（已验证）

- 整数：`Int`/`UInt`/`Int16`/`UInt16` `-> i32`（16 位值在 `i32` 容器中
  保持符号扩展/`& 0xFFFF` 不变式），`Int64`/`UInt64` `-> i64`；`Bool -> i1`，
  `Unit` 返回 `void`、参数 `ptr`（null）。
- aarch64 符号带前导 `_`，riscv64 不带；C 驱动用
  `extern ... __asm__("_name")` 适配。
- 独立 i32 `ICmp` 在 aarch64 后端按 64 位比较，负参数会错；现有规避是
  比较前 `SExt` 到 i64。**新代码涉及的比较（包括数组下标/长度比较）
  一律复用 `comparison_operands` 的 SExt 规避**（无符号 32 位用
  `ZExt` 到 i64 + 无符号谓词；64 位直接在 `i64` 上比较）。
- MoonMIR 只有有符号 `Div`/`Rem`（无符号也映射到同一 `Div`/`Rem`），
  故无符号 `/`、`%` 降级为运行时 `mb_udiv32`/`mb_urem32`/
  `mb_udiv64`/`mb_urem64`；16 位归一化用 `<< 16`/`>> 16` 位移对
  而非 trunc/extend（riscv64 后端的 `andi` 立即数限 12 位，
  `andi a0, a0, 65535` 汇编器拒绝）。`Array[Int64]`/`Array[UInt64]`
  元素为 `i64`，用 `mb_array_make_raw64`/`mb_array_push_int64`/
  `mb_array_append_int64`；16 位数组复用 i32 值数组运行时。
- `Module::addFunction` 在无基本块时是 declaration；MoonMIR
  `translate_llvm_module` 把 `isDeclaration()` 的函数登记到
  `external_functions` 并跳过，不生成汇编；对它的 `createCall` 发射
  普通外部调用。运行时函数因此无需在 IR 里实现，只需声明签名。
- `createGEP(ptr, i32_ty, [zero, idx])` 做 `ptr + idx * 4` 字节偏移；
  `createLoad(i32_ty, gep)` / `createStore(value, gep)` 读/写元素。
  `createCall` 要求实参类型与声明参数类型严格相等（`ptr` 统一）。

## 2. 设计决定

### 2.1 对象头：直接复用上游布局（最小化）

复用 `moonbit_object` 的 8 字节头（`rc` + `meta`），payload 紧随其后：

| 类型 | kind | meta | payload |
|---|---|---|---|
| `Array[Int]` / `Array[Bool]` | `VAL_ARRAY (1)` | 元素个数 `len` | `int32_t[len]` / `i1`（按 `Bool` 存） |
| `String` | `VAL_ARRAY (1)` | 码元个数 `len` | `uint16_t[len]`，末尾补一个 0 码元 |
| `Array[String]` / `Array[Array[...]]`（引用元素） | `REF_ARRAY (2)` | 元素个数 `len` | `void *[len]`（每个元素是 `header + 1` 指针，数组拥有其引用） |

与上游一致的点：指针 = `header + 1`；`meta` 读长度；`rc` 低 5 位
保留 kind，count 占 bits 5..31（`count << 5`）。这样前端生成的
对象在未来接入上游运行时（`moonbit_incref`/`decref`/`moonbit_malloc_array`
等）时布局不需要再改。

### 2.2 分配器与 GC 策略：树形引用计数（首版已实现）

- **分配**：运行时 C 函数（`frontend/runtime/runtime.c`）用系统 `malloc`
  分配 `sizeof(header) + payload`，初始化 `rc = (1 << 5) | kind`、
  `meta = len`。不 vendoring 上游运行时，只参考 ABI，单独评估后置。
- **引用计数（树形 RC）**：`mb_incref` 把 count 加一；`mb_decref`
  把 count 减一，到 0 时 `mb_drop_object` 释放：`REF_ARRAY` 先递归
  `mb_decref` 每个 `void *` 元素（嵌套引用数组逐层释放），再 `free`
  头部。`rc` 为负（static/immortal 哨兵）时 incref/decref 均跳过。
  前端在所有所有权转移点生成 incref/decref（见下条），`let` 绑定、
  函数参数、数组元素、调用实参等都在作用域结束或转移时释放，
  验收驱动以 `mb_live_count()`（已分配未释放的 headed 对象计数）
  证明所有前端分配对象在函数返回后归零。
- **所有权模型（lowering 不变量）**：`lower_expr` 返回的每个计数
  对象值都是**新鲜所有权**：变量读一律 incref（`let mut` 读 load
  后 incref，`env` 读——参数与不可变 `let` 绑定——也 incref 绑定
  值）；下标读 incref 元素；字面量/调用返回新对象。消费方必须
  decref，除非所有权转移到新所有者：
  - 数组字面量：元素转移给新数组（`mb_ref_array_make_raw`），不 incref；
    值元素数组同理（无计数）。
  - 下标写：新元素转移给数组，store 后 decref 旧元素；`let mut`
    赋值：store 后 decref 旧值；`String +` 拼接：调用后 decref 两操作数。
  - 调用实参：新鲜引用转移给被调用函数；函数/闭包参数作用域
    （`param_scope`）在返回时 drop（`TEReturn` 经 `unwind_scopes(0)`）。
  - `let`/`let mut`：绑定拥有 RHS 值；`drop_scopes` 栈按层记录计数
    绑定（不可变 `let` 存 SSA 值，`let mut` 存 alloca 槽、drop 时
    load 当前值），正常结束逆序 drop，`return`/`break`/`continue`
    经 `unwind_scopes` 释放被退出的作用域。`for x in` 元素每轮迭代
    拥有一份引用，迭代结束（或 break/continue unwind）decref。
  - 闭包：不可变引用捕获存入环境对象时 incref，环境对象拥有该
    引用（闭包体不 decref）；环境对象本身是有头 kind-3 RC 对象
    （`mb_closure_make_raw`），`ResFn` 与普通堆对象一样参与
    incref/decref，归零时走 `mb_drop_closure_env` 释放捕获并
    释放 shell。闭包调用后 callee 的新鲜引用在调用返回后
    释放（`call_closure_value`）；`map`/`filter` 的回调引用
    在循环 merge 块释放一次。
  - 丢弃的表达式（`TESeq`/`TELetDiscard`）decref 其新鲜值。
- **循环回收（trial deletion，已实现）**：`mb_decref`/`mb_decref_shell`
  把 cycle-capable 对象（`REF_ARRAY`、kind-3 闭包环境，或
  `meta != 0` 的 REGULAR struct/enum）的计数减到仍 > 0 时登记为
  possible root（rc bit 4 in-root 标志 + 缓冲列表）；`mb_incref`
  清除 in-root 标志。登记后仍可归零释放的对象在释放前经
  `mb_unlink_root` 摘除缓冲条目——否则回收时读已释放块（已被
  `malloc` 复用为无关对象），把新对象的首字误当头；该缺陷由
  submodule env/fs 子集的分配搅动首次暴露，修复后 895 行双架构
  验收全绿。
  `mb_collect_cycles()` 在分配安全点（缓冲超过 64 个 chunk 时由
  `mb_alloc_with_kind` 轮询）与 `mb_flush_cycles()`（驱动在
  live-count 检查前调用）时运行：候选集 = 仍带 in-root 的
  possible root 向子指针闭包扩展（从未被 decref 的 enum 成员
  也会被拉入）；用地址哈希表计数每个候选的内部边；`count ==
  internal` 的候选无外部引用，一次 force-drop（直接递减子
  指针、非候选子归零时走 `mb_drop_object`），其余候选原样
  保留。struct/enum 的子指针布局由前端生成的
  `mb_register_layouts()` 注册（`meta = (layout_id << 8) | tag`，
  偏移按 `DataLayout` 计算）；闭包环境以 `meta = layout_id` 注册，
  归零时经 `mb_register_layout_drop` 附带的 `mb_drop_closure_env`
  释放捕获（见 2.6）。运行时不改写 rc 的 cycle-status
  位、不改子槽（与上游在位递减不同，用计数判据等价替代）。
  候选集哈希表初始容量 1024，按 70% 负载因子翻倍扩容
  （上限仅受内存约束），不再因候选集超限 `abort`——代价是每次
  扩容一次堆分配、收集时间随候选集线性增长。
  限制：单线程（`runtime.c` 的全局状态无锁，见 2.6 注记）；
  布局注册须在首个生成函数前调用；`VAL_ARRAY`（Int/Bool/String）
  不参与扫描（无子指针）。
  验收：`cycle_self`/`cycle_two`/`cycle_chain`/`cycle_array_ring`
  四个环用例 + `mb_live_count()=0`（双架构）。
- **限制与 TODO**：
  - `handle` 体内 `return`/`break`/`continue` 提前退出经
    `unwind_handles` 恢复处理器栈并释放帧（与 `unwind_scopes` 同
    模式；`LoopTarget.handle_depth` 记录循环入口深度），正常完成
    路径与提前退出共享 `restore_handle`。恢复直接用压帧块定义的
    SSA 栈头/帧指针值（支配所有退出块）；#345 的 alloca 槽规避已
    移除，跨块存活由 MoonMIR 的 PostRA caller-saved 保存/恢复兜底
    （见 README “已知限制与偏差” 第 1.3 节的 MoonMIR 干涉图缺口
    说明）。
  - `mb_alloc_raw` 裸内存仅剩 handler 帧（`mb_free_raw` 在正常
    `handle` 完成路径释放）；闭包环境已改为有头 kind-3 对象，
    不再泄漏。
- **越界**：运行时不做边界检查（与 MiniMoonbit 的 `array_int_get`
  一致）；越界是未定义行为，验收用例不覆盖。后续可加 `panic` 检查。

### 2.3 Array[Int] 与 String 的表示与操作

- `Array[Int]` 值在 IR 中是 `ptr`（指向 payload 首元素）。字面量
  `[e0, e1, ...]`：先求值所有元素（左到右），按元素种类调用
  `mb_array_make_raw(len)`（`VAL_ARRAY`，`Int`/`Bool`）或
  `mb_ref_array_make_raw(len)`（`REF_ARRAY`，`String`/`Array[...]`），
  再逐个 `store` 元素到 `GEP` 地址。引用元素所有权转移给新数组，
  不 incref。空数组 `[]` 也走同一路径（`len = 0`），不使用
  上游 static 单例——“每个字面量都是新对象”的不变量更清晰，
  且 `meta` 读取路径统一。
- 索引读 `a[i]`：`GEP(ptr, i32_ty, [0, i])` + `load i32`（引用元素
  为 `GEP(ptr, ptr_ty, [0, i])` + `load ptr` 后 incref）；索引写
  `a[i] = v`：先 load 旧引用元素，`GEP` + `store` 新值，store 后
  decref 旧元素。`a[i] += v` 等增量赋值（仅 `Int`）：
  load → 算术 → store（与现有 `TEAssign` 的 aug 逻辑同构）。
- `xs.length()`（`DotApply`，零参、`length` 方法）：读
  `header->meta`，即 `GEP(ptr, i32_ty, [-1, 0])` + `load i32`
  （`header - 1` 的 `rc` 在 `[-1]`，`meta` 在 `[-1, 1]`——实际用
  `[-1, 1]` 偏移）。实现上用 `GEP` 以 `i32_ty` 为 pointee、
  索引 `[-1, 1]`（第二维下标 1 是 meta 字段）。下标读/写与
  `length()` 共用同一 `GEP` 模式，避免引入结构体类型。
- `String` 值在 IR 中同样是 `ptr`（`uint16_t*`）。字面量：提取器
  解码 parser 给出的原始转义文本（`\n \t \r \\ \" \' \0 \u{XXXX}`，
  未知转义报错），lowering 时把每个码元发射为 `i16` 常量，
  调用 `mb_string_make_raw(len)` 后逐个 `store i16`。`s.length()`
  与数组共用 meta 读取路径。字符串拼接 `+`：调用
  `mb_string_concat(a, b)`（读两边 meta，分配新对象，memcpy 两段
  码元，补 0 终止符）；调用后 decref 两操作数的引用（见 2.2）。
- `Array[Int]` / `String` 作为函数参数与返回值：均为 `ptr`，与
  `Unit` 参数的 `ptr` 约定同类，但语义不同——`ptr` 是真实对象
  指针，函数体内可读可写（`let mut` 数组变量用 alloca 存 ptr，
  `a[i] = v` 通过 load 出的 ptr 写入，效果对所有别名可见——与
  MoonBit 的引用语义一致）。

### 2.4 与现有 lowering 的衔接点

- `Ty` 增加 `TyArray(elem)`、`TyString`；`ResTy` 增加
  `ResArray(elem)`、`ResString`（已泛型化，不再是 `Array[Int]` 专用）。
  `ty_to_res`/`res_to_ty`/`ty_name`/`res_name` 同步。
  `phi_type`、`return_type_for_ty`、`param_type_for_ty`、
  `alloca_type` 增加 `ptr` 分支（`Array[T]`/`String` 都是 `ptr`）。
- `extract_type`：`Name("Array", [elem])` → `TyArray(elem)`，`elem`
  接受 `Int`/`Bool`/`String`/`Array[...]`/`TyVar(_)`/`TyFn`（函数
  类型元素作 kind-3 闭包环境存入 `REF_ARRAY`）；`Name("String", [])`
  → `TyString`；其他新类型拒绝。
- `extract_expr`：
  - `Constant(String)` → `SStringLit(decoded)`；
  - `Array(exprs, is_iter=false)` → `SArrayLit(elements)`；
    `is_iter=true`（迭代器字面量）与 `ArraySpread`/`ListComprehension`
    拒绝；
  - `ArrayGet` → `SIndexGet`；`ArraySet` → `SIndexSet`；
    `ArrayAugmentedSet` → `SIndexSet`（带 aug op）；
  - `DotApply(self, "length", args=[], return_self=false)` →
    `SLength`；其他方法名/带参 `length` 拒绝；
  - `ForEach`：`expr` 不是范围 `Infix` 时，若是普通表达式则尝试
    `SForEachArray`（`for x in xs { ... }`，xs 须为 `Array[T]`）；
  - `Infix("+")` 在 typecheck 层分流：两边 `String` → 拼接。
- typecheck：
  - `SArrayLit`：元素必须全为同一 `Int`/`Bool`/`String`/`Array[...]`
    （严格，拒绝 `Never` 与混合类型）；结果 `ResArray(elem)`。
  - `SIndexGet`：数组 `Array[T]`、下标 `Int` → `T`。
  - `SIndexSet`：数组 `Array[T]`、下标 `Int`、值 `T` → `ResUnit`；
    aug 只允许 `+ - * / %` 且值与元素须为 `Int`。
  - `SLength`：`Array[T]` 或 `String` → `ResInt`。
  - `SStringLit` → `ResString`；`String + String` → `ResString`，
    混合 `Int + String` 报错。
  - `SForEachArray`：迭代表达式须为 `Array[T]`，绑定变量为 `T`
    （只读）；`let mut` 绑定不允许（循环变量只读）。
- lowering：
  - 运行时声明在 `lower_program` 里统一注册（`mb_array_make_raw`、
    `mb_ref_array_make_raw`、`mb_string_make_raw`、`mb_string_concat`、
    `mb_incref`、`mb_decref`），无基本块的 declaration。
  - `TEArrayLit` / `TEStringLit`：先求值元素/发射常量，再调用
    make_raw，再逐个 store。元素求值在调用 make_raw **之前**完成，
    避免调用后插入点被打乱。
  - `TEIndexGet`：`GEP` + `load`，引用元素再 incref；`TEIndexSet`：
    `GEP` + `store`，引用元素 store 后 decref 旧元素，aug 时先
    load 再算术再 store。
  - `TELength`：`GEP(ptr, i8, [-8])` + struct 字段 1 `load i32`，
    并 decref 目标的新鲜引用。
  - `TEBin("+")` 且操作数 `String`：`call mb_string_concat` 后
    decref 两操作数。
  - `TEForEachArray`：`i` 从 0 到 `length-1` 的计数循环，`xs[i]`
    读出赋给只读绑定变量（引用元素 incref 后每轮迭代结束
    decref），与 `TEForEach` 的 range 循环同构，区别是上界用
    `length()` 而非缓存的 `hi`，且步进为 `+1`、条件 `i < length`。
  - `TEVar` / `TELet` / `TELetMut` / `TECall`：`ResArray(T)` /
    `ResString` 与 `ResInt`/`ResBool` 一样走值环境；计数对象读
    一律 incref（见 2.2 所有权模型）；`let mut` 分配 `ptr` alloca
    （与 Int/Bool 同构，只是 alloca 类型是 `ptr`）。

### 2.5 不在本期范围

- `pop` 等可变方法（`push`/`append` 已在 2.7 落地）、`for x in xs`
  的 `String` 迭代、`match` 上的数组/字符串模式、切片 `xs[a:b]`、
  字符串索引/比较、转义以外的字符串操作。
- 循环回收（trial deletion，见 2.2）；树形引用计数已实现。
- 顶层 `let`/`const`、import、struct/enum/tuple。

### 2.6 泛型 `Array[T]` 与闭包环境对象（泛型/闭包里程碑）

- **元素类型**：`Array[T]` 的 `T` 可为 `Int`/`Bool`（值元素，
  `VAL_ARRAY`）、`String`/`Array[...]`（引用元素，`REF_ARRAY`，
  任意嵌套深度）、函数类型（`REF_ARRAY`，元素是 headed kind-3
  闭包环境对象，`mb_decref` 归零经 `mb_drop_closure_env` 释放，
  无需专用数组 drop helper）以及泛型函数的 `TyVar`（单态化后落回
  上述类型）。引用元素已与 2.2 的
  incref/decref/drop 插入点一并实现（`mb_ref_array_make_raw`、
  元素转移/替换、作用域 drop）。struct 字段与 enum variant 参数
  的函数类型走同一表示：字段/参数是 `ptr`（kind-3 闭包环境），
  `mb_drop_<Name>` 按 `rc >> 5 == 1` 守卫逐字段 `drop_value`
  （`ResFn` 经 `mb_drop_closure_env`），字段读 incref、字段写
  drop 旧值；`match` 绑定函数参数时按计数绑定 incref 入作用域
  drop。`let mut` 注解参与推断：注解先解析，空数组字面量从注解
  取元素类型，非空初值时注解严格校验。
- **泛型单态化**：泛型函数 `fn [T] ...` 不生成代码；调用点按参数
  模式统一（`unify_ty`）推断类型实参，实例以 `name__T1_T2` 命名，
  工作列表不动点求解（实例体内再调泛型函数也会登记新实例）。
  `Array[T]` 元素读写按实例化的元素类型（`i32`/`i1`）选择 GEP/load/store
  形式。
- **泛型 `struct`/`enum`**：`struct Box[T] { mut v : T }` /
  `enum Wrapper[T] { Wrap(T); NoWrap }` 的声明经 parser 0.4.10
  的 `TypeDecl.params` 解析（仅名称 binder，无约束）；`TypeName`
  无类型实参位，故实例化由字面量/构造的实参值类型统一推断
  （无参 variant 从上下文期望类型推断）。每个不同的实参组合在
  类型检查期物化为具体声明 `Box__Int`/`Wrapper__Array__Int`（实例
  键只用 `[A-Za-z0-9_]`，`Array[T]` 编为 `Array__T`、函数类型编为
  `Fn_...__...`，可解码回 `Ty`），布局与 `mb_drop_<Name>` /
  `mb_drop_array_<Name>` 按实例生成；未被实例化的泛型声明不生成
  代码。`Option[T]` 仍未支持。
- **闭包环境对象**：有头 kind-3 RC 对象（`mb_closure_make_raw`，
  `meta = layout_id`），布局为 struct `{ ptr fn, 捕获字段... }`：
  字段 0 是实现函数指针，其余按捕获首次使用顺序排列。不可变捕获
  存值类型（`i32`/`i1`/`ptr`），`let mut` 捕获存其 alloca 的
  `ptr`，闭包写回同一存储。实现函数为独立符号
  `<parent>__closure_<id>`，首参为环境指针；调用先 `load` 字段 0
  再 `createCallPtr` 间接调用。捕获签名（类型 + 可变性）去重为
  layout id（在 struct/enum id 之后分配），注册偏移表与
  `mb_register_layout_drop`（`mb_drop_closure_env`）到
  `mb_register_layouts()`。不可变引用捕获存入环境时 incref，
  环境对象拥有该引用；环境归零时 `mb_drop_closure_env` 按
  layout 分派：`rc >> 5 == 1` 时逐字段 `drop_value` 释放计数
  捕获，再用 `mb_decref_shell` 释放 shell（不得用 `mb_decref`——
  kind-3 归零会回头进入同一 helper，无限递归）。`mb_decref` 归零
  与 cycle collector 的 force-drop 均经同一 helper。`ResFn` 已
  加入 `is_counted_ty`，变量读取/参数/调用/drop 全部按 RC 处理。
  **单线程限制**：`runtime.c` 的全部全局状态（`mb_live_objects`、
  possible-root 缓冲、哈希表、布局表、`mb_collecting`）以及
  `__mb_handler_stack` 均无锁；多线程调用未定义。需要多线程时
  须先给这些全局状态加锁并处理 `mb_incref`/`mb_decref` 的原子性。
  验收：`discard_closures`/`discard_greeters`/`discard_nested_closures`
  （建后即弃的闭包环境）+ `mb_live_count()=0`（双架构）。

### 2.7 core 兼容第一步：extern C 绑定与 extern 边界所有权

- **盘点结论**（`moonbitlang/core` fec5d50，只读参考；`moonbitlang/
  moonbit-native-runtime` 已有副本）：native 后端没有 `%println` /
  `%print` intrinsic 映射，`Int::to_string` / `Bool::to_string` /
  `String::parse_int` / `Array::push` / `append` / `map` / `filter`
  在 core 中都是纯 MoonBit 层（依赖 `Show` trait、`StringView` 与
  可变缓冲区模型），无法直接复用。故首版收敛为“前端内置调用 +
  `runtime/runtime.c` 的 extern C 入口”，签名对齐 core 的语义，
  覆盖 `Int`/`Bool`/`String` 的 `to_string` 与 `println`/`print`、
  十进制 `parse_int`（radix 10、拒绝越界/非数字）以及 `Array[T]` 的
  `push`/`append`/`map`/`filter`（元素 `Int`/`Bool`/`String`/`Array[...]`）。
- **入口清单**（`lower_program` 的 `runtime_decls`，aarch64 用
  `__asm__("_mb_*")` 别名）：`mb_print_string` / `mb_println_string`、
  `mb_int_to_string` / `mb_bool_to_string`、`mb_parse_int`、
  `mb_array_push_int` / `mb_array_push_bool` / `mb_array_push_ref`、
  `mb_array_append_int` / `mb_array_append_bool` / `mb_array_append_ref`。
  `String::to_string` 是恒等：`TETostring` 对 `String` 只 incref 后
  返回同一指针，不分配新对象。
- **extern 边界所有权**（`lower_expr` 的新鲜所有权不变量在边界上
  的具体化）：调用方把新鲜所有权交给 extern 入口，入口内部负责
  decref 它。`mb_print_string`/`mb_println_string` 读完字符串后
  decref 参数（`TEPrint` 不再 dec）；`mb_parse_int` 解析后 decref
  参数（`lower_as_value` 的 incref 与之抵消，参数作用域仍 dec
  参数本身——C 驱动因此需给 `parse_int` 参数多一引用，见
  `c/main.c` 的 `s2`/`s3`）；`mb_int_to_string`/`mb_bool_to_string`
  返回 rc=1 的新鲜 `String`。`push`/`append` 运行时函数接管
  `let mut` alloca load 出来的引用与实参的新鲜引用，分配新对象
  拷贝（引用元素转移、不 incref）后返回新鲜所有权，lowering 把它
  store 回 alloca；`let mut` 作用域 drop 仍按槽值 dec，计数保持
  恒定 1。`map`/`filter` 不进 extern：lowering 直接生成索引循环，
  逐元素 incref 后经 `createCallPtr` 调用闭包（实参新鲜所有权
  转移给闭包参数作用域），结果写入预分配（`map`）或逐个 push
  增长（`filter`）的数组；源数组在循环结束时 dec 一次。
- **限制**：`push`/`append` 每次分配新对象（无容量缓存），`let mut`
  接收者是硬性要求（不可变 `let` 的 push/append 拒绝）；`println`/
  `print` 只支持 `Int`/`Bool`/`String`（无 `Show` trait、数组/函数
  值拒绝）；`parse_int` 仅 radix 10、无下划线/进制前缀，非法输入
  trap（`abort()`）而非返回 `Error`；`map`/`filter` 的闭包参数只
  能是单参 `(T) -> U` / `(T) -> Bool`，且回调内不可用 `break`/
  `continue` 跳出外层循环（循环是 lowering 生成的，不在 typecheck
  的 `LoopCtx` 栈上）。

### 2.8 runtime submodule 子集：env / dir / utf + 同步 fs 层

- **submodule 文件**（git submodule `../moonbit-native-runtime/`，项目根目录），
  上游 `moonbitlang/moonbit-native-runtime`，固定在 `4d24a89`，Apache-2.0，
  只读不改）：链接 `runtime.c`/`runtime_core.c` 与
  `{env.c,dir.c,utf.c}`，头文件取自其 `include/{moonbit.h,
  moonbit-fundamental.h,moonbit_runtime.h,moonbit_simd.h}`。头布局
  兼容（8 字节头 `rc`/`meta`、kind 低 2 位、`meta` 为数组长度；
  上游 kind 3 `REF_VALTYPE_ARRAY` 本子集未用，kind 3 仍为闭包环境）。
  前端自有 `runtime/mb_helpers.c` 桥接上游符号：`moonbit_make_string_raw`/
  `moonbit_make_bytes_raw`/`moonbit_make_ref_array_raw` 转发到上游
  分配器（对象即普通 RC 堆对象）；`moonbit_empty_int8_array`/
  `moonbit_empty_ref_array` 为静态 immortal 空数组（count 位全 1，
  `mb_decref` 提前返回）；`moonbit_allocator_init` 空操作；
  `moonbit_make_external_object` 用单块 `malloc` 手写头（count 1、
  kind 0、meta 0，不计入 `mb_live_objects`——仅 env.c 的单调时钟
  辅助使用）；`moonbit_panic` 打印 `PanicError` 后 `abort()`。
  aarch64 上 MoonMIR 给全部符号加 `_` 前缀，`mb_helpers.c` 以
  `__asm__("_moonbit_*")` 转发包装对齐（`alias`/`.set` 均无法
  引用定义在 env.c 的符号）。
- **符号面盘点**（`nm -u` 实测）：env.c 仅依赖上述桥接符号；
  dir.c 无上游符号依赖（仅隐式 `moonbit_panic` 声明问题）；
  utf.c 自包含；`fs.c` 依赖 `thread_pool.c` 的 `moonbit_rt_make_job`、
  `moonbit_rt_get_current_worker`、cancellable-region 助手与
  epoll/event-bus 全套，**未链接**——其导出入口是异步 job，
  本前端单线程无 worker 基础设施。
- **暴露的内置子集**（前端内置名，非 core `import`；core `env`
  同步、`async/fs` 全异步、无同步 `read_file`/`write_file`，故语义
  对齐 core 的同步部分并以同步形式降级）：`getenv(key) -> String?`
  （`moonbit_rt_get_env_var` 的 `exists` 标志 → `Option[String]`；
  键/值经 `mb_bytes_from_string`/`mb_string_from_bytes` 做 UTF-16↔UTF-8
  转换，缺失返回 `None`）；`setenv(key, value) -> Unit` /
  `unsetenv(key) -> Unit`（submodule 入口借用参数，lowering 调用后
  decref 转换出的 Bytes）；`read_file(path) -> String`（`mb_fs_read_file`，
  同步 `*_sync` 语义的 libc 直实现：`fopen`/`fread` 整文件读后
  UTF-8 解码）；`write_file(path, data) -> Unit`（`mb_fs_write_file`，
  `fopen("wb")` + `fwrite`）；`exists(path) -> Bool`（`mb_fs_exists`，
  `access(F_OK)`，`NotFound` → `false`，永不 raise）。可失败的
  `read_file`/`write_file` 要求 `try` 或 `raise` 声明函数（与
  `parse_int` 等同一 `in_try` 门控）：失败时运行时把 `Failure`
  消息留在 `mb_parse_error_msg`，lowering 经 `branch_on_io_result`
  走 `store_raise_channel`（`mb_parse_error` 通道），与
  `lower_parse` 结构一致；`mb_fs_*` 接管并 decref 路径/数据实参。
  UTF-8 非法序列时 `read_file` 亦 raise；`mb_bytes_make_raw` 保留
  一个尾随 NUL 字节供 submodule C 入口按字符串读取。
- **验收**：`examples.mbt` 新增 10 个探测函数，`c/main.c` 先
  `setenv` + 落盘种子文件再调用；`verify_cross.sh` 双架构实跑
  895 行与手算一致（原 885 行不回退），末尾 `mb_live_count()=0`。
- **限制**：单线程维持现状；`getenv`/`setenv`/`unsetenv` 仅
  ASCII-faithful 子集（UTF-8 非法值 `getenv` 返回空 `String`）；
  fs 层无目录遍历/元数据/异步（`dir.c` 已链接但暂无内置
  暴露）；`mb_fs_*` 的错误消息走单线程全局 `mb_parse_error_msg`，
  与 parse 失败共用。

## 3. 验收

- 新增端到端用例：`array_literal_sum`、`array_index_assign`、
  `array_length`、`array_for_in_sum`、`string_length`、
  `string_concat_length`，接入 `examples.mbt`、`c/main.c`、
  `c/expected.txt`，`verify_cross.sh` 双架构（riscv64/aarch64 +
  qemu）实跑与手算一致；原有 53 行 acceptance 不回退。
- `moon test --target native -p wzzc-dev/frontend` 全绿；
  新增 `objects_test.mbt`（IR 结构）与 `objects_negative_test.mbt`
  （拒绝诊断）。
- 泛型/闭包里程碑：`verify_cross.sh` 双架构 77 行（原 63 行 + 泛型
  实例化 7 行 + 闭包 7 行）与手算一致；`generics_test.mbt`（4）与
  `closures_test.mbt`（5）全绿（当时含 `Array[String]` 拒绝诊断，
  已由引用计数里程碑取代）。
- 引用计数回收里程碑：`Array[String]`/`Array[Array[Int]]`（含
  三层嵌套）全链路放行；`verify_cross.sh` 双架构 91 行（原 81 行
  + 引用元素数组 9 个用例 + `mb_live_count()=0` 泄漏检查）与手算
  一致；workspace `moon test` 442/442；新增 `refcount_test.mbt`（6）
  断言 `mb_ref_array_make_raw`、下标读/写 incref/decref 顺序、
  `let mut` 重赋值与 `for x in Array[String]` 每轮引用计数。
- core 兼容第一步：`println`/`print`、`Int`/`Bool`/`String`
  `to_string`、`parse_int`、`Array::push`/`append`/`map`/`filter`
  接入 `runtime/runtime.c` 的 extern C 入口（见 2.7）；
  `verify_cross.sh` 双架构 118 行（原 91 行 + core 用例 27 行，
  含 `mb_live_count()=0`）与手算一致；workspace `moon test`
  447/447；新增 `core_test.mbt`（5）断言 extern 调用、索引循环
  与拒绝诊断。

# frontend：最小 MoonBit 子集前端

`frontend` 是 workspace member `wzzc-dev/frontend`（版本 `0.1.0`），把一个小型 MoonBit 子集从源码一路降到 MoonLLVM IR，再由 MoonMIR 生成 riscv64 与 aarch64 汇编。它只使用上游 `moonbitlang/parser@0.4.10` 与 `moonbitlang/lexer@0.4.5` 做词法/语法分析，没有改 parser。`MoonLLVM` 与 `either` 未作任何修改；`MoonMIR/aarch64/Convert.mbt` 有一处阻塞性 bug 修复（`loadaddr` 发射 Mach-O 的 `@PAGE`/`@PAGEOFF` 定位符、Linux ELF 的 GAS 直接拒绝，改为 `adrp label` + `#:lo12:label`），见“已知限制与偏差”第 1.2 节。

## 管线

```
MoonBit 源码
  └─ effects_preprocess.mbt parse_effect_declarations（源码预处理：parser 0.4.10 无 effect 语法）
       └─ moonbitlang/parser parse_string ──> @syntax.Impl / reports
            └─ ast.mbt  extract_program ──> SubProgram（子集 AST，遇到超出子集的节点即报 FrontendError）
                 └─ typecheck.mbt check_program ──> TypedProgram（最小类型检查）
                      └─ lower.mbt lower_program ──> MoonLLVM @IR.Module
                           ├─ @riscv64.compile ──> riscv64 汇编文本
                           └─ @aarch64.compile ──> aarch64 汇编文本
```

### 文件职责

| 文件 | 职责 |
| --- | --- |
| `parse_smoke.mbt` / `parse_smoke_test.mbt` | 验证 `moonbitlang/parser::parse_string` 在当前工具链可编译并解析示例源码（smoke 返回 impl 数量） |
| `effects_preprocess.mbt` | 源码预处理（parser 0.4.10 无 `effect`/`handle`/`resume` 语法）：剥离 `effect` 声明并记录签名；把 `handle { body } with E { op(...) => body ... }` 重写为 `__mb_handle("E", { body }, __mb_clause("op", fn(bind, __cont_idx, __cont_val) { body }))`；语句位置 `raise E.op(args)` 改写为 `let _ = E.op(args)`（块末表达式保留 `raise`，`let _ = raise ...` 丢弃关键字） |
| `ast.mbt` | `FrontendError` 公共错误、`Ty`、`SubExpr`/`SubFunc`/`SubProgram`；从 `@syntax` 节点提取子集并给出带源码位置的错误（`parse error at ...`、`unsupported ...`、`... not supported in the subset`）；字符串字面量转义解码（`\n`/`\t`/`\r`/`\\`/`\"`/`\'`/`\0`/`\u{XXXX}`） |
| `typecheck.mbt` | `ResTy`（整数 `Int`/`Int64`/`UInt`/`UInt64`/`Int16`/`UInt16`/`Byte`、`Char`、`Bool`/`Unit`/`Never`/`Array[T]`/`String`/`Bytes`/函数类型）、`TypedExpr`/`TypedFunc`；预收集函数签名，检查变量、调用、运算符、`if`、`match`、`let`、`return`、序列与函数返回值、数组/字符串/字节操作；泛型调用点单态化（统一类型参数并记录实例）与闭包捕获分析 |
| `lower.mbt` | `Lowerer`；32/16 位整数 `-> i32`、64 位整数 `-> i64`、`Bool -> i1`、`Unit` 返回 `void`/参数 `ptr`；`Array[T]`/`String` 为 `ptr`（堆对象）；生成 entry/then/else/merge、match test/case/merge 基本块与 PHI，处理提前 `return` 后的死块；注册运行时声明 `mb_array_make_raw`/`mb_array_make_raw64`/`mb_ref_array_make_raw`/`mb_string_make_raw`/`mb_string_concat`/`mb_closure_make_raw`/`mb_alloc_raw`/`mb_free_raw`/`mb_register_layout_drop`/`mb_incref`/`mb_decref`/`mb_abort`、整数 `to_string`/`parse`/`udiv`/`urem` 辅助；堆对象所有权转移与 `drop_scopes` 作用域 drop（引用计数回收，见“降级与 ABI 约定”）；闭包环境对象分配（有头 kind-3 RC 对象）与间接调用；effect 处理器栈（全局 `__mb_handler_stack` 链表帧）与同步 dispatch/resume 降级 |
| `compile.mbt` | 公共 API：`compile_ir(source)`、`riscv64_assembly(source)`、`aarch64_assembly(source)`，全部 `raise FrontendError` |
| `examples.mbt` | 端到端验收源程序 `acceptance_source()`（fib、if/else、match、let、算术/比较/逻辑、Unit 参数/返回、Array[Int]/String 对象操作、泛型函数实例化、闭包捕获/高阶调用、effect `handle`/`raise`/`resume`、整数宽度回绕/移位屏蔽/无符号除法与 16 位截断） |
| `cmd/main/main.mbt` | CLI：打印 `===== IR =====`、`===== RISCV64 =====`、`===== AARCH64 =====` 三段输出 |
| `c/main.c` / `c/expected.txt` | C 驱动调用生成的函数并手工计算期望输出（334 行）；含按 `moonbit_object` 头布局手工构造的 `Array[Int]`/`String`/`Array[String]` 参数（按所有权转移给每个被调用函数授予一个引用加一个 C 自有引用），以及 `mb_live_count()` 泄漏检查（所有前端分配对象归零） |
| `runtime/runtime.c` | 最小堆对象运行时：`mb_array_make_raw`（`VAL_ARRAY`，元素为 `Int`/`Bool`）、`mb_ref_array_make_raw`（`REF_ARRAY`，元素为 `void *` 引用）、`mb_string_make_raw`、`mb_string_concat`（系统 `malloc` + 8 字节头）、`mb_bytes_make_raw`/`mb_bytes_concat`（`Bytes` 的 `i8` 载荷 `VAL_ARRAY`）、`mb_incref`/`mb_decref`（decref 到 0 释放；`REF_ARRAY` 递归释放元素；kind-3 闭包环境归零经 `mb_drop_closure_env`；decref 后仍 > 0 的 cycle-capable 对象登记为 possible root）、`mb_live_count`（已分配未释放堆对象的计数，供验收泄漏检查）、`mb_closure_make_raw`（有头 kind-3 闭包环境对象）、`mb_alloc_raw`/`mb_free_raw`（无头裸内存，仅 handler 帧）、`mb_struct_make_raw`/`mb_enum_make_raw`（kind 0 有头 struct/enum 对象，`meta = (layout_id << 8) \| tag`）、`mb_register_layout`/`mb_register_layout_drop`/`mb_collect_cycles`/`mb_flush_cycles`（trial-deletion 循环回收，候选集哈希表 1024 起翻倍扩容，见 `object-model-design.md` 2.2）、`mb_abort`（无 handler 时 effect raise 的 trap）。**单线程**：全局状态无锁 |
| `object-model-design.md` | 对象模型调研与设计记录：上游 `moonbit-native-runtime` 头布局、MiniMoonbit 对照、分配/GC 取舍、衔接点 |
| `verify_cross.sh` | 生成汇编、用 `riscv64-linux-gnu-gcc` / `aarch64-linux-gnu-gcc` 汇编链接（连 `runtime/runtime.c`）、`qemu-riscv64-static` / `qemu-aarch64-static` 运行并 diff 期望输出 |
| `basic_test.mbt`、`ops_test.mbt`、`calls_test.mbt`、`control_test.mbt`、`loops_test.mbt`、`assembly_test.mbt`、`negative_test.mbt`、`objects_test.mbt`、`objects_negative_test.mbt`、`generics_test.mbt`、`closures_test.mbt`、`effects_test.mbt`、`refcount_test.mbt`、`structs_test.mbt`、`enums_test.mbt`、`traits_test.mbt` | 测试驱动覆盖：IR 结构、两架构汇编结构、失败诊断、数组/字符串对象模型、泛型单态化、闭包捕获/高阶调用、effect 声明与 handler/resume、引用元素数组与引用计数所有权转移、struct/enum/trait 降级与拒绝诊断 |
| `test_support_test.mbt` | 测试辅助（非测试用例）：`assert_has`、`assert_not_has`、`ir_of`、`riscv_of`、`aarch64_of`、`failure_of`、`expect_failure` |

## 子集定义（v1）

由顶层 `fn`、命名 `struct`/`enum` 声明、`trait`/`impl` 声明（以及 `effect` 声明）组成的程序；源码必须是 `moonbitlang/parser` 能解析的 MoonBit 语法。

### 类型与函数签名

- 类型包括整数 `Int`（`Int32` 别名）、`Int64`、`UInt`（`UInt32` 别名）、`UInt64`、`Int16`、`UInt16`、`Byte`（无符号 8 位）、字符 `Char`（Unicode 标量值，码点存 `i32`），浮点 `Float`（32 位）与 `Double`（64 位），以及 `Bool`、`Unit`、`Array[T]`、`String`、`Bytes`、函数类型 `(T1, ...) -> T`、元组类型 `(T1, T2)`（arity >= 2；单元素 `(T,)` parser 归一化为 `T`，不构成元组）与已声明的命名 `struct`/`enum` 类型；其他类型（`Int8`、`Int?`、`_`/Any、对象类型、未声明的命名类型）报错。元组是计数字堆对象（每元素一个载荷槽，`ptr`），按形状分配 layout id 与 `mb_drop_tuple_<key>` 辅助函数（`key` 形如 `Tuple2_Int_Int`，arity 前缀保证嵌套编码可逆）；可作函数参数/返回值、`struct` 字段、`enum` variant 参数与 `Array[T]` 元素；字段访问 `.0`/`.1`、构造 `(e1, e2)`、`let (a, b) = ...` 解构与元组模式匹配均支持。`Int32`/`UInt32` 是 core 中 `Int`/`UInt` 的别名名，按同宽处理。命名类型在 typecheck 时按声明表解析（`TyNamed` → `TyStruct`/`TyEnum`）。`Array[T]` 的元素支持值类型整数（`Int`/`Int64`/`UInt`/`UInt64`/`Int16`/`UInt16`/`Byte`）与 `Char`、`Float`/`Double` 与 `Bool` 及引用元素 `String`/`Array[...]`（任意嵌套深度）/已声明的命名 `struct`/`enum`/函数类型 `(T1, ...) -> T`；引用元素数组以 `REF_ARRAY` 块存放 `void *` 元素并按所有权转移管理引用计数（函数元素是 kind-3 闭包环境对象，`mb_decref` 归零经 `mb_drop_closure_env` 释放）。`Array[T]`、`String` 与 `Bytes` 是堆对象，IR 中为 `ptr`（见对象模型一节）。`Byte` 存 `i32` 容器（值域 `[0, 255]`，每次运算后 `and 255` 归一化）；`Bytes` 是元素为 `Byte` 的 `VAL_ARRAY` 堆对象、载荷为 `i8`，与 `Array[Byte]`（`i32` 元素）区分。`Char` 存 `i32` 容器（码点 `0..=0x10FFFF` 排除代理区 `0xD800..=0xDFFF`，只做比较/相等、`to_int`/`to_uint` 恒等与 `to_string` UTF-16 编码，不参与算术）。
- `fn name(p : Int, q : Bool, u : Unit, xs : Array[Int], s : String) -> Int { body }`
  - 参数必须带显式类型注解，不能是丢弃参数 `_`，不能重复，不支持具名参数（`x~`）或可选参数（`?`/默认值）。
  - 返回类型可省略；省略时按 `-> Unit` 处理。
  - 不支持方法/类型前缀（`Foo::bar`）、`async`、`nocancel`、`noraise`、错误类型、属性、`where` 子句、`extern`/`declare` 无函数体声明。
- 泛型函数：`fn [T] id(x : T) -> T { ... }`。类型参数只能出现在签名（参数/返回）与 `Array[T]` 元素位置，未被使用的类型参数（调用点无法推断报错）。单约束 trait 约束 `fn [T : Trait] f(...)` 支持：调用点统一推断出具体类型后检查该类型是否有对应的 trait impl（无 impl 时报 `... does not implement trait ...`）；每个类型参数最多一个约束、约束须为未限定的 trait 名、多个约束须写成 `T : A, U : B`（逗号分隔的两个 binder）。调用点按参数模式统一推断（`unify`），每个不同的类型实参组合单态化为一个具体函数，命名为 `name__T1_T2`（如 `id__Int`、`head__Bool`）；未被调用的泛型函数不生成任何代码。实例化在工作列表上做不动点求解，递归与嵌套泛型调用（实例体内再调泛型函数）均可。
- 顶层其他声明（`test`、`let`/`const`、`type` 别名/元组 `struct`/`enum`、`import`、`using`）一律报错。命名 `struct`/`enum`（含泛型 `struct Box[T]`/`enum Wrapper[T]`，见下）、`trait` 与 `impl` 已支持（见下）。

### 表达式

| 特性 | 子集语义 | 类型检查/降级摘要 |
| --- | --- | --- |
| 整数字面量 | 十进制、带符号/十六进制由 parser 提供；后缀区分宽度：无后缀 `42`（`Int`）、`42L`（`Int64`）、`42U`（`UInt`）、`42UL`（`UInt64`）；`Int16`/`UInt16` 无后缀，上下文期望类型时按 core 截断规则归一化（`40000` → `-25536`）；`Byte` 无后缀，上下文期望类型时按 `Int32::to_byte` 截断到低 8 位（`258` → `2`） | `Int`/`UInt`/`Int16`/`UInt16`/`Byte` 存 `i32`，`Int64`/`UInt64` 存 `i64`；`9223372036854775808L` 接受为 INT64_MIN 量值（其否定即 INT64_MIN）；非法字面量报 `invalid integer literal` |
| `Byte` 字面量 | `b'A'`、`b'\x41'`、`b'\o101'`、简单转义 `b'\n'`/`b'\\'` 等（parser 提供 `Constant::Byte`，提取器解码为 `0..255`） | 存 `i32` 容器；多于一个字符、`\u` 转义或越界八进制报 `invalid byte literal` |
| `Bytes` 字面量 | `b"Hello"`（`Constant::Bytes`）；转义含 `\xHH`/`\oOOO`/`\uXXXX`/`\u{...}`/`\0`，普通字符按 UTF-8 编码 | `call @mb_bytes_make_raw(len)` 后逐个 `store i8`；`VAL_ARRAY` 堆对象，与 `Array[Byte]` 区分 |
| `Char` 字面量 | `'A'`、`'é'`、`'中'`、`'😀'`（parser 提供 `Constant::Char`，按 UTF-16 代理对重组为码点）；转义 `\n \t \r \b \f \\ \' \"`、`\xHH`、`\oOOO`、`\uXXXX`、`\u{...}` | 存 `i32` 容器（码点）；非 Unicode 标量（代理区）或 `> 0x10FFFF` 报 `not a valid Unicode scalar value` / `exceeds U+10FFFF`；字面量 `match` 模式同样解码 |
| 浮点字面量 | `2.25F`（`Float`，后缀 `F`）；无后缀 `2.25`（`Double`）；在 `Float` 期望类型上下文中无后缀小数按 core 语义收窄为 `Float`；一元负号：`Double` 字面量由 parser 折进字面量、`Float` 字面量保留为一元 `-` | `Float` 存 `float`、`Double` 存 `double`；字面量按十进制解析（`@string.parse_double` 后 `Float::from_double` 收窄）；非法字面量报 `invalid float literal` / `invalid double literal` |
| 布尔/Unit 字面量 | `true`、`false`、`()` | `i1`、`Unit`（`void` 返回 / `ptr` 参数） |
| 变量与 `let` | 参数、`let x = e`、`let _ = e`；同名 `let` 可遮蔽 | RHS 不能是 `Never`；`Unit` 可绑定；后续表达式可见 |
| 运算 `+ - * / %` | 同宽度整数 `T -> T`，算术溢出按 core 语义**回绕**（两's补码截断，不 trap）；有符号 `/`、`%` 用 `SDiv`/`SRem` 截断朝零；`Float`/`Double` 四则运算为 IEEE 754 浮点（`fadd`/`fsub`/`fmul`/`fdiv`），`%` 为截断余数（符号随被除数） | 整数两边必须为相同整数类型，不接受 `Never`；无符号 `/`、`%` 走运行时 `mb_udiv32`/`mb_urem32`/`mb_udiv64`/`mb_urem64`（MoonMIR 只有有符号除法）；浮点两边必须为相同浮点类型，`%` 走运行时 `mb_fmod32`/`mb_fmod64`（MoonMIR 两后端无 `frem` 发射） |
| 位运算 `& \| ^`、`<<`、`>>` | 同宽度整数 `T -> T`；移位量恒为 `Int`，按位宽屏蔽（`& 31` / `& 63`）；有符号 `>>` 算术、无符号 `>>` 逻辑 | `&`/`\|`/`^` 两边须同宽度；`<<`/`>>` 左边须整数、右边须 `Int`；`<<=`/`>>=`/`&=` 等 parser 本身即拒绝（增量赋值只生成 `[+\-*/%]=`） |
| 比较 `< <= > >=` | 同宽度整数 `T -> Bool`；有符号用 `SLT` 等、无符号用 `ULT` 等；`Float`/`Double` 用有序谓词 `olt`/`ole`/`ogt`/`oge`（NaN 使全部比较为假）；`Char` 按码点无符号比较 | 整数两边须同宽度整数；32 位操作数先 `SExt`（有符号）/`ZExt`（无符号）到 i64 再比较（见已知限制）；16 位与 `Byte` 值按容器不变式直接比较（无符号谓词） |
| `Byte` 运算与转换 | `Byte` 四则/位运算/`<<`/`>>`（移位量 `& 31` 后按 i32 运算再截断，`>>` 逻辑移位）、比较；`Int`/`Byte` 的 `.to_byte()` 与 `Byte(x)` 按 `Int32::to_byte` 截断低 8 位；`Byte` 的 `to_string()`（十进制）；`Byte` 字面量模式（`match`）按 `& 0xFF` 归一化 | `Byte` 存 `i32` 容器；每次运算后 `and 255` 归一化到 `[0, 255]`；`/`/`%` 用 `SDiv`/`SRem`（容器值恒非负，等价于 core 的有符号 Int32 除法后截断）；`to_string` 走 `mb_uint_to_string` |
| 相等 `== !=` | 整数、`Bool` 或浮点均可，两边类型一致 | 两边严格匹配：同宽度整数、`Bool`/`Bool` 或相同浮点类型（浮点用有序 `oeq`/`one`，NaN 与自身不相等） |
| 逻辑 `&& \|\|` | `Bool -> Bool` | 两边严格为 `Bool`；**短路**：先求 LHS，`&&` 为假或 `\|\|` 为真时跳过 RHS（生成 `rhs`/`merge` 基本块 + PHI；RHS 中 `return` 等终止路径不参与 PHI） |
| 一元 `!`、`-`、`+` | `!Bool -> Bool`、整数 `-x`/`+x`（宽度保持，`-` 回绕）、浮点 `-x`/`+x`（`fneg`）；core 的 `~`/`lnot` 不支持：parser 拒绝 `~`，`.lnot()` 方法不在白名单 | `!` 降级为 `xor i1 true`；整数 `-` 降级为 `0 - x`，浮点 `-` 降级为 `fneg`；`+` 为恒等（parser 内部将其变为 `~+` 调用，提取器显式映射为 `SUn("+", ...)`） |
| `if` 表达式 | `if c { t } else { e }` / `if c { t }` | 条件必须是 `Bool`；带 `else` 分支用 loose-unify（允许 `Never`）；不带 `else` 的 then 分支必须是 `Unit` 或 `Never`，结果 `Unit` |
| `match` 表达式 | `match x { 0 => e; other => e2 }`；enum scrutinee 可用构造器模式 `Circle(r) => ...` / `Square(w, h) => ...` / `Dot => ...`（可嵌套）；元组 scrutinee 可用元组模式 `(a, b) => ...`（含嵌套构造器/元组/字面量）；数组 scrutinee 可用数组字面量模式 `[a, b] => ...`、`[head, ..rest] => ...`、`[.., last] => ...`（`..` 余部可绑名或匿名；`..` 后可跟尾部固定元素）；任意 case 可带 guard：`Some((a, b)) if a > b => ...` | scrutinee 为整数时模式只允许同宽度整数字面量（`Int`/`Int64`/`UInt`/`UInt64` 用对应后缀，`Int16`/`UInt16` 用无后缀字面量按截断归一化）、`_`、绑定变量；`Bool` 时只允许布尔字面量；enum scrutinee 允许构造器模式（payload 模式为任意可嵌套模式：字面量/绑定/嵌套构造器/元组/数组）与 catch-all；元组 scrutinee 要求元组模式 arity 与类型逐元素一致；数组 scrutinee 要求 `Array[T]`，固定元素递归检查，余部绑定为 `Array[T]`；带 guard 的 case 不参与穷尽性与重复检查，guard 求值为 `Bool`，失败继续下一个 case（guarded catch-all 不必最后）；区间/或模式/记录/map/别名/类型标注/字符串与字节展开模式都拒绝 |
| 捕获完整 match | 整数必须以 `_` 或绑定 catch-all 收尾；`Bool` 必须覆盖 `true` 和 `false` 或 catch-all 收尾；enum 必须覆盖全部 variant 或 catch-all 收尾；元组与数组 scrutinee 必须以未带 guard 的 `_`/绑定 catch-all 收尾 | 重复字面量/构造器模式报错；case body 用 loose-unify；绑定模式绑定 scrutinee/相应 variant 参数类型 |
| 函数调用 | 直接调用顶层函数（未限定名、位置参数）或函数值变量 | 签名预收集，允许前向调用与递归；参数数量必须一致、类型严格匹配（不接受 `Never` 参数）；泛型函数调用点按参数模式统一推断类型参数并单态化；不支持具名/可选参数 |
| 闭包字面量 | `(x : Int) => x + 1`（箭头）与 `fn(x : Int) -> Int { ... }`（`fn` 形式）；参数必须带注解，返回类型可省略（省略时从 body 推断；含带值 `return` 的未注解闭包会被拒绝） | 捕获分析：自由变量按首次使用顺序装入环境对象（`mb_closure_make_raw` 分配有头 kind-3 RC 对象 `{ ptr, 捕获值... }`），不可变捕获按值存入，`let mut` 捕获存其 alloca 的 `ptr` 以共享写；实现函数为独立符号 `<parent>__closure_<id>`，首参为环境指针；调用时 `load` 字段 0 得到函数指针并用 `createCallPtr` 间接调用。无捕获时环境仍为 `{ ptr }`。`return` 退出闭包本身（不影响外层函数）；不支持递归闭包（闭包不能捕获自身） |
| `return` | `return e` 或 `return` | `return e` 要求 e loose-unify 到声明返回类型；无值 `return` 只允许 `Unit` 返回类型；`return` 表达式类型为 `Never` |
| 序列与分组 | parser 的序列/分组表达式 | 序列前部表达式依次求值，若前部出现 `Never` 则整体为 `Never`，否则取最后表达式类型；分组表达式递归提取 |
| `while` 循环 | `while cond { body }`，结果 `Unit`；`label~: while ...` 可带 label | 条件必须是 `Bool`；`while ... else` 拒绝（parser 直接报 parse error）；降级为 `while_cond_`/`while_body_`/`while_merge_` 三块，body 结束回边到 cond |
| C 风格 `for` 循环 | `for i = init; cond; i = step { body }`，结果 `Unit`；`label~: for ...` 可带 label | 恰好一个 init 绑定、一个 step 绑定且 step 必须更新同一变量；条件可省略（`for i = 0; ; step {}`）；`for ... else`、`where`、多绑定拒绝；降级为 `for_cond_`/`for_body_`/`for_step_`/`for_merge_` 四块，循环变量为 alloca |
| `for x in` 整数范围 | `for i in lo..<hi`、`lo..=hi`、`lo..<hi`、`lo>=..hi`、`lo>..hi`，结果 `Unit`；`label~: for ...` 可带 label | 恰好一个变量模式、空 init/continue_block；两端界必须为 `Int`（bounds 只求值一次）；降级为 `for_each_cond_`/`for_each_body_`/`for_each_step_`/`for_each_merge_` 四块，循环变量为 i32 alloca，含端点用 `<=`/`>=`，反向范围每次步进 `-1` |
| `let mut` 与赋值 | `let mut x = e`；`x = e`；`x += e` / `-=` / `*=` / `/=` / `%=` | 类型由初始值推断，注解（若有）须为 `Int`/`Bool`/`Unit`/`Array[Int]`/`String`；赋值只允许写 `let mut`/`for` 变量，类型严格匹配；`+=` 等只允许整数或 `Float`/`Double`（浮点用 `fadd` 等与 `mb_fmod*`）；`let` 同名遮蔽外层 `let mut` 后不可再赋值；`let mut` 用 alloca/load/store 降级，读取走 load |
| `Array[T]` 字面量与下标 | `[e0, e1, ...]`（元素全为 `Int`、全为 `Bool`、全为 `String`、全为同一嵌套 `Array[...]`，或全为同一命名 `struct`/`enum`，无 spread）；`a[i]` 读、`a[i] = v` 写、`a[i] += v` 等增量写（增量写只支持整数或 `Float`/`Double`）；`xs.length()` | 字面量先求值全部元素，再按元素种类 `call @mb_array_make_raw(len)`（值元素，`VAL_ARRAY`）或 `call @mb_ref_array_make_raw(len)`（引用元素，`REF_ARRAY`）并逐个 `store`（元素类型由首元素决定；引用元素所有权转移给新数组，不 incref）；`Array[Float]`/`Array[Double]` 用 `mb_array_make_raw_float`/`_double`；下标用 `[0 x T]` 数组型 GEP（`T` 为 `i32`/`i1`/`float`/`double`/`ptr`）；`length()` 读对象头 `meta`（`GEP i8, -8` 后 struct 字段 1）；增量写先 load 再算术再 store；下标越界未定义（无边界检查） |
| `String` 字面量与拼接 | `"..."`（转义 `\n`/`\t`/`\r`/`\\`/`\"`/`\'`/`\0`/`\u{XXXX}`，解码为 UTF-16 码元）；`a + b` 拼接；`s.length()` | 字面量 `call @mb_string_make_raw(len)` 后逐个 `store i16`；拼接 `call @mb_string_concat`（运行时读两边 `meta`、分配新对象、memcpy 两段码元），两操作数的引用随后 decref；`length()` 与数组共用头 `meta` 读取路径；其他字符串运算（索引、比较、切片、插值）拒绝 |
| `for x in` 数组迭代 | `for x in xs { body }`（`xs` 须为 `Array[T]`，`T` 可为 `Int`/`Bool`/`String`/`Array[...]` 或命名 `struct`/`enum`），结果 `Unit`；`label~: for ...` 可带 label | 入口读一次 `length()` 缓存为上界；降级为 `for_each_array_cond_`/`for_each_array_body_`/`for_each_array_step_`/`for_each_array_merge_` 四块，索引 i32 alloca 步进 `+1`，条件 `i < length`（SExt 规避）；循环变量是数组元素的借用视图（直接 load 数组元素指针，不 incref），body 内读取循环变量时按普通变量读 incref 产生自有所有权，只读（不可赋值），body 中 `break`/`continue` 与循环一致；数组本身在循环结束后由 merge 块 drop |
| `let mut` 与赋值（对象） | `let mut xs : Array[T] = ...`、`let mut s : String = ...`；`xs = ...`、`s = ...` | 与标量同构：`ptr` alloca 存对象指针，读取走 load（计数对象 load 后 incref）；`xs[i] = v` 通过 load 出的指针写入，对所有别名可见（引用语义）；`x = v` store 前先 load 旧值、store 后 decref 旧值 |
| `break` / `continue` | `break`、`continue`、`break label~`、`continue label~` | 结果 `Never`；无 label 跳最内层循环，有 label 跳匹配的外层循环（内层同名遮蔽）；`break` 带值参数、`continue` 带参数拒绝；`break` 跳 merge 块，`continue` 跳条件块（C 风格 `for` 跳 step 块）；循环外或 label 不匹配报错 |
| effect 声明 | `effect Name { op(p : T, ...) -> Ret; ... }`（顶层；参数类型/返回类型只支持 `Int`/`Bool`/`Unit`/`String`，可省略 `->` 默认为 `Unit`；`effect`/`handle`/`resume` 均非 parser 0.4.10 关键字，由 `effects_preprocess.mbt` 预处理） | 声明被预处理剥离并记录签名；同名 effect/操作报错；`raise` 的 error 类型注解不受影响（仅识别语句位置的限定调用） |
| effect 操作调用 | `raise E.op(args)` 或裸 `E.op(args)` | 仅限定调用形式；`raise` 仅在语句位置/块末表达式/`let _ = raise ...` 等可解析位置接受，其余（infix、函数实参、`let` RHS）需用裸 `E.op(...)`；未知 effect/操作、arity/参数类型不符报错；降级为处理器栈 dispatch（见降级约定） |
| `handle` / handler 子句 | `handle { body } with E { op(bind, ...) => clause_body; ... }` | body 按 enclosing 环境检查；每个子句按操作签名绑参数、检查 body（`resume_ty` = 操作返回类型）；子句重建为捕获自由变量的闭包；无子句/未知操作/绑定 arity 不符报错。`handle` 只能出现在一处表达式（预处理仅在顶层扫描；函数体内亦可） |
| `resume` | 子句体内 `resume(value)` 或裸 `resume()` | 仅 handler 子句体内合法（否则报错）；值须 loose-unify 到操作返回类型，`resume()` 只允许 `Unit` 返回操作；降级为子句闭包函数的 `return`（同步单次 resume） |
| core：`println`/`print` | `println(x)` / `print(x)`，`x` 为整数/`Float`/`Double`/`Bool`/`String`，结果 `Unit`；`println` 末尾换行，`print` 不换行 | 提取为 `SPrint`；整数/`Float`/`Double`/`Bool` 先经各自的 `mb_*_to_string` 转为 `String`，再 `call @mb_println_string` / `@mb_print_string`（UTF-16 码元写 UTF-8）；extern 入口读完后 decref 参数，`String` 实参的 `lower_as_value` incref 与之抵消；无 `Show` trait，数组/函数值拒绝 |
| core：`to_string` | `x.to_string()`，`x` 为整数/`Float`/`Double`/`Bool`/`String`，结果 `String` | `Int`/`Int16` 经 `mb_int_to_string`、`Int64` 经 `mb_int64_to_string`、`UInt`/`UInt16` 经 `mb_uint_to_string`、`UInt64` 经 `mb_uint64_to_string`（十进制）分配新鲜对象；`Float` 经 `mb_float_to_string`（`%.9g`，可往返）、`Double` 经 `mb_double_to_string`（`%.17g`，可往返；与 core Ryu 最短拼写可能不同，如 `2147483648` vs core 的 `2147483600`，数值可读回一致）；`Bool` 经 `mb_bool_to_string`；`String` 恒等（incref 后返回同一指针）；其他类型拒绝 |
| core：`parse_int` 等 | `parse_int` → `Int`、`parse_int64` → `Int64`、`parse_uint` → `UInt`、`parse_uint64` → `UInt64`、`parse_double` → `Double` | `call @mb_parse_int`/`@mb_parse_int64`/`@mb_parse_uint`/`@mb_parse_uint64`（十进制；有符号允许前导 `-`、无符号拒绝符号；拒绝空串/非数字/越界，trap）；`parse_double` 经 `mb_parse_double`（`strtod`，须整串消费）；extern 入口解析后 decref 参数。core 无 `parse_float`，前端不提供 |
| core：`Array::push`/`append` | `xs.push(v)` / `xs.append(other)`，`xs` 必须是 `let mut` 数组变量，`v`/`other` 元素类型一致，结果 `Unit` | 提取为 `SPush`/`SAppend`；运行时 `mb_array_push_int`（32/16 位值元素）/`_int64`（64 位）/`_float`/`_double`/`_bool`/`_ref`、`mb_array_append_int`/`_int64`/`_float`/`_double`/`_bool`/`_ref` 接管 alloca load 出的引用与实参新鲜引用，分配新对象拷贝（引用元素转移、不 incref）并返回新鲜所有权，lowering store 回 alloca；每次分配新对象（无容量缓存）；不可变 `let` 接收者拒绝 |
| core：`Array::map`/`filter` | `xs.map((x : T) => U)` → `Array[U]`；`xs.filter((x : T) => Bool)` → `Array[T]` | lowering 生成索引循环（`map_cond_`/`map_body_`/`map_step_`/`map_merge_`，`filter_*` 同构）；逐元素 incref 后经 `createCallPtr` 调用闭包（实参新鲜所有权转移给闭包参数作用域）；`map` 预分配结果数组填入，`filter` 逐个 push 增长；回调内 `break`/`continue` 拒绝（循环不在 `LoopCtx` 栈上） |
| core：`Array::get` | `xs.get(i)` → `Option[T]`（`Some(elem)` 在界内、`None` 越界含负索引；core 现行为 `T?`，不 trap） | 提取为 `SGet`；`0 <= i < length` 有符号范围检查，`Some` 载荷 incref（与下标读同构）；实例化复用内置泛型 `Option[T]` 单态化（`mb_enum_make_raw` tag 0/1，见 `lower_get`） |
| core：`Array::set` | `xs.set(i, v)`，接收者须 `let mut` 数组变量，结果 `Unit` | 提取为 `TESet`；原地 store（不重分配），越界（`i < 0` 或 `i >= length`）trap `mb_abort`（core `guard!` 语义；前端无 raise 渠道）；引用元素先 load 旧值、store 新值、再 drop 旧值 |
| core：`Array::contains` | `xs.contains(v)`，元素仅 `Int`/`Bool`/`String`，结果 `Bool` | 提取为 `SContains`（与 `String::contains` 共用解析，按接收者类型分流）；线性扫描 `==`；String 元素经运行时 `mb_string_range_equal`（码元比较，接管两操作数引用）；空数组返回 `false` |
| core：`Array::slice` | `xs.slice(start, end?)` → `Array[T]`（新鲜拷贝，元素 incref；`end` 缺省为长度） | core 只有返回 `ArrayView[T]` 的 `exact_view`/`get_view`/`clamped_view`，无返回 `Array[T]` 的 `slice`；前端无 `ArrayView`，故实现为拷贝语义。越界（`start < 0` / `start > end` / `end > length`）trap `mb_abort`（对应 core `exact_view` 的 `guard`） |
| core：`Array::rev` / `rev_in_place` | `xs.rev()` → 新鲜 `Array[T]`（源数组不变）；`xs.rev_in_place()`（接收者须 `let mut`）原地反转，结果 `Unit` | core 无 `reverse`/`reverse_in_place`，只有 `rev`/`rev_in_place`（`builtin/array.mbt`）。`rev` 提取为 `SRev`：按 `length` 分配新数组、倒序 `load`/`incref`/`store`；`rev_in_place` 提取为 `SRevInPlace`（须 `SVar` 接收者）：交换 `i` 与 `length-1-i` 对（`i < length/2`），引用元素直接换槽（不 incref/decref） |
| core：`Array::sort` | `xs.sort()`，接收者须 `let mut`，元素仅有序标量 `Int`/`Int64`/`UInt`/`UInt64`/`Int16`/`UInt16`/`Byte`/`Char`/`Float`/`Double`，结果 `Unit` | core `Array::sort(self : Array[T]) -> Unit`（`[T : Compare]`，原地、不稳定）；前端降级为插入排序（`sort_outer_*`/`sort_inner_*` 循环，标量临时变量移位，实际稳定）：整数经 `comparison_operands` 加宽比较（有/无符号按类型），`Float`/`Double` 用有序 `fcmplt`（NaN 不满足 `<`，原地不动）。`sort_by`（比较器 `(T, T) -> Int32`）/`sort_by_key`（键提取函数）未接入：前端无 `Compare` 闭包比较器的降级路径；`Float` 在 core 无 `Compare` impl，前端仍按有序浮点比较支持 |
| core：`Array::copy` | `xs.copy()` → 新鲜 `Array[T]`（逐元素拷贝，引用元素 incref；空数组得空数组） | 提取为 `SCopy`；与 `rev` 共用 `alloc_array_payload` 分配，按下标逐个 `load`/`incref`/`store`，源引用最后 drop |
| 前端扩展：`Array::contains_all` | `xs.contains_all(other)` → `Bool`（`other` 的每个元素都出现在 `xs` 中，多重性忽略；空 `other` 得 `true`；两边可为 `Array`/`ArrayView`；元素仅 `Int`/`Bool`/`String`/`Char`） | core **无**此方法（已查 `builtin/pkg.generated.mbti` 全量 `Array::` 清单）。提取为 `SContainsAll`：两源各 lower 一次、整轮持有；外层遍历 `other`，内层扫描 `xs`（与 `lower_array_contains` 同构，含 String 的 `mb_string_range_equal` 路径），首个缺失跳 `contains_all_miss` drop 两源返回 `false`，遍历耗尽经 `contains_all_done` drop 返回 `true` |
| 前端扩展：`Array::concat` | `a.concat(b)` → 新鲜 `Array[T]`（`a` 的元素在前、`b` 的在后；任一侧可为空；引用元素 incref，两源不变） | core **无** `Array::concat`（只有 `Iter::concat`/`Iter2::concat`；数组拼接的 core 拼写是 `a + b`（`Add` impl）或原地 `a.append(b)`）。提取为 `SConcat`：分配 `a.length() + b.length()`，两遍 `concat_copy_pass`（共享偏移 alloca）逐个 `load`/`incref`/`store`，两源引用最后 drop |
| core：`String::contains` | `s.contains(sub)`，结果 `Bool` | 空针返回 `true`；针长 > 串长返回 `false`；否则 naive 扫描 `mb_string_range_equal`（UTF-16 码元比较，两操作数引用每次扫描 incref 后交运行时 decref） |
| core：`String::substring` | `s.substring(start, end?)` → `String`（`end` 缺省为长度；偏移按 UTF-16 码元计，与 `String::length` 一致） | 提取为 `SSubstring`；运行时 `mb_string_substring` 拷贝码元序列、接管源串引用；越界 trap `mb_abort`（core `guard!` 语义） |
| core：`String::find`（含 `index_of` 别名） | `s.find(sub)` / `s.index_of(sub)` → `Int?`（`Some(偏移)` / `None`；偏移按 UTF-16 码元计，空针匹配位置 0、针长 > 串长为 `None`） | core 当前无 `index_of`（`pkg.generated.mbti` 仅 `find`）；前端提取为 `SStringFind` 并将 `index_of` 接受为同义拼写；运行时 `mb_string_index_of` 搜索并接管两操作数引用（缺失返回 -1），lowering 转为 `Option[Int]` 单态化（`mb_enum_make_raw` tag 0/1，见 `lower_string_find`） |
| core：`String::split` | `s.split(sep)` → `Array[String]`（core 返回 `Iter[StringView]`，前端收集为新鲜 `Array[String]`） | 提取为 `SStringSplit`；运行时 `mb_string_split` 按码元搜索分隔符（连续分隔符产空串、首尾分隔符产空首/尾、未找到产单元素原串、空分隔符按单个 UTF-16 码元切分、空串 + 空分隔符得空数组），每片为新鲜 String，`REF_ARRAY` 引用计数与 `#331`/`#337` 一致；接管两操作数引用 |
| core：`String::trim` | `s.trim(chars~?)` → `String`（core 返回 `StringView`，前端物化为新鲜 `String`；`chars~` 缺省 `"\t\n\r "`，仅接受标注参数，位置参数拒绝） | 提取为 `SStringTrim`；运行时 `mb_string_trim` 按 UTF-16 码元逐个检查首尾集合成员（代理对需两半都在集合内才裁掉），接管源串与 `chars` 引用 |
| core：`String::to_lower` / `to_upper` | `s.to_lower()` / `s.to_upper()` → 新鲜 `String`（仅 ASCII 字母折叠：`'A'..'Z'` +32 / `'a'..'z'` -32，其余码元含非 ASCII 字母与代理对半原样拷贝） | 提取为 `SStringCase`；运行时 `mb_string_case_fold` 逐码元折叠、接管源串引用。core 源码注释 `TODO: deal with non-ascii characters`，前端同样不做 Unicode 大小写映射 |
| core：`Bytes::make` / `Bytes::from_array` | `Bytes::make(len, init : Byte)`（`len < 0` 得空对象）；`Bytes::from_array(xs : Array[Byte])`（拷贝） | `call @mb_bytes_make_raw(len)` 后填充循环逐个 `store i8`（负长分支只分配一次空对象）；`from_array` 逐个 `load i32` → `trunc i8` 拷贝；源数组引用随后 decref。parser 将 `Bytes::make` 解析为 `Apply(Method(...))`，提取器在 `Apply` callee 分流 |
| core：`Bytes` 下标 / `length` / `get` | `bs[i]` → `Byte`（越界未定义）；`bs.length()`；`bs.get(i)` → `Byte?`（越界含负索引 `None`） | 下标 `load i8` 后 `zext` 到 `i32` 容器（与 `Array[Byte]` 的 `i32` 元素区分）；`length()` 读头 `meta`；`get` 复用 `lower_get` 的范围检查与 `Option[Byte]` 单态化 |
| core：`Bytes` 拼接 / 转换 | `a + b` → 新 `Bytes`；`bs.to_array()` → `Array[Byte]`（拷贝）；`s.to_bytes()` → UTF-16LE 字节序列 | 拼接 `call @mb_bytes_concat`（两操作数 decref）；`to_array` 逐个 `load i8` → `zext i32` 拷贝；`to_bytes` 逐字节拷贝 `2 * length` 字节（String 载荷已为小端 `i16` 码元，字节序即 UTF-16LE）；目标引用随后 decref |
| `struct` 声明与构造 | `struct Point { x : Int; mut y : Int }`；`let p = Point::{ x: 1, y: 2 }` | 字段类型支持 `Int`/`Bool`/`String`/`Array[...]`（任意嵌套）与已声明的命名 `struct`/`enum`；函数类型作字段拒绝；字面量须恰好覆盖全部字段且类型严格匹配；`struct` 为有头堆对象（`mb_struct_make_raw(size)`，kind 0，payload 为按声明顺序的字段 `struct` 类型），IR 中为 `ptr`，引用计数与 `Array`/`String` 一致；计数字段的所有权由降级生成的 `mb_drop_<Name>` 辅助函数处理（见降级约定） |
| 泛型 `struct`/`enum` | `struct Box[T] { mut v : T }`；`enum Wrapper[T] { Wrap(T); NoWrap }`；`Box::{ v: 41 }`、`Wrap(7)`、`NoWrap` | 字段/variant 参数可写声明的类型参数 `T`（及 `Array[T]` 等复合形）；`TypeName` 无类型实参位，实例化由字面量/构造的实参值类型推断（统一 `T`），无参 variant（如 `NoWrap`）从上下文期望类型（调用实参、字段值、注解、数组首元素）推断；每个不同的实参组合物化为一个具体声明 `Box__Int`/`Box__Array__Int`，布局与 `mb_drop_<Name>` 按实例生成，未被实例化的泛型声明不生成代码；裸泛型名（`Box`）与 arity 不符报错；泛型声明体提及未声明的类型参数报错。内置泛型 `Option[T]`（`Some(T)`/`None`，见下）走同一单态化路径 |
| 字段访问与赋值 | `p.x` 读；`let mut p` 下 `p.y = v`、`p.y += v` 等写 | 读：load 接收者新鲜引用 → 字段 GEP load → 计数字段 load 后 incref（读产生自有所有权）→ decref 接收者；写仅限 `let mut` 变量接收者且字段须声明 `mut`，写计数字段时先 load 旧值、store 新值、再 drop 旧值（`mb_drop_<Type>` 或 `mb_decref`），增量写仅 `Int`；嵌套路径 `a.b.c = v` 拒绝 |
| `enum` 声明与构造 | `enum Shape { Circle(Int); Square(Int, Int); Dot }`；`Shape::Circle(3)`、`Square(2, 5)`、`Dot` | variant 参数支持 `Int`/`Bool`/`String`/`Array[...]`（任意嵌套）与已声明的命名 `struct`/`enum`；函数类型作 variant 参数拒绝；variant 名全局唯一；有头堆对象（`mb_enum_make_raw(tag, size)`，kind 4，`meta` 存 variant 序号，payload 为参数 `struct` 类型；零参数 variant 用 `i8` 占位）；计数 payload 的释放由降级生成的 `mb_drop_<Name>` 按 tag 分派 || `trait` / `impl` | `trait Greeter { greet(self : Self) -> Int }`；`impl Greeter for Point with greet(self) { ... }` | 方法首参须为 `self : Self`；impl 首参 `self` 可省略注解；impl 方法返回类型可省略（继承 trait 声明，含 `Self` 替换）；不支持 trait 继承；方法调用 `p.greet(args)` 按接收者具体类型静态分发到 `impl_<Trait>_<Type>_<method>` 函数，`self` 为首参；无对应 impl 报错 |
| 泛型 trait 方法与约束 | trait 方法 `fn [A] sized_of(self : Self, v : A) -> Int`；impl 方法 `fn [A] sized_of(self, v : A) { ... }`；函数约束 `fn [T : Greeter] greet_of(t : T) -> Int` | 泛型 trait 方法按调用点统一推断并单态化为 `impl_<Trait>_<Type>_<method>__<T1>_<T2>`；impl 声明中方法级量化须与 trait 方法一致（arity 不符报错）；函数级约束在调用点检查具体类型是否有对应 trait impl（无 impl 报错）；约束检查只探测该 trait 是否有任一方法 impl（不逐方法核对）；parser 0.4.10 不支持 `trait T[A]` 声明形式（见已知限制第 4 节），也不支持 impl 级量化 `impl [A] ...`；`[T : A + B]` 形式拒绝（每个类型参数最多一个约束） |
| `Array[struct]` / `Array[enum]` | `Array[Point]`、`Array[Shape]` 字面量、下标读写、`length()` 与 `for x in` 迭代 | struct/enum 作为 `REF_ARRAY` 元素（`ptr`）；元素释放由降级生成的 `mb_drop_array_<Elem>` 辅助函数处理（逐个调用 `mb_drop_<Elem>` 后释放数组外壳）；`push`/`append` 的引用元素分支与 `String`/`Array[...]` 相同 |

类型检查规则要点：

- 严格位置（运算符操作数、调用参数、`let` RHS、`if` 条件）遇到 `Never` 会报错（`... but the expression never returns`）；loose 位置（`if` 分支、`match` case body、`return` 值、函数 body 结果）允许 `Never` 与任意类型统一。
- 函数签名先全部登记，重复函数名、重复参数名在提取或检查阶段报错。
- 空 `match` 报 `match requires at least one case`；Unit scrutinee 报 `match in the subset only supports Int, Bool and enum scrutinees, found Unit`；非穷尽 enum match 报 `non-exhaustive match on '...': variant '...' is not covered`。
- 所有错误以 `FrontendError(String)` 抛出，消息包含位置（parser/extraction 阶段）或上下文名称（typecheck/lowering 阶段）。

### 降级与 ABI 约定

- 整数参数/返回/值：`Int`/`UInt`/`Int16`/`UInt16`/`Byte` 存 `i32`，`Int64`/`UInt64` 存 `i64`；`Char` 存 `i32` 容器（码点，比较/相等用无符号谓词，`to_int`/`to_uint` 为恒等）；`Float`：`float`，`Double`：`double`；`Bool`：`i1`；`Unit` 返回：`void`；`Unit` 参数：`ptr`（函数内部映射为 null pointer，不读取 C 传入的寄存器值）。`Int16` 的 `i32` 容器保持符号扩展不变式、`UInt16` 保持 `& 0xFFFF` 不变式、`Byte` 保持 `& 0xFF` 不变式——每次运算后用 `and` 掩码归一化（不用 `<< 16`/`>> 16` 位移对：两个 64 位目标上 `shl`/`lshr` 操作整个 64 位寄存器，位移对是恒等式而非掩码；也不用 trunc/extend：MoonMIR 会把 trunc+sext 发成同样的位移对）。`Int16` 的符号扩展用分支无关的 `xor 0x8000; sub 0x8000` 完成。`Array[Int64]`/`Array[UInt64]` 用 `mb_array_make_raw64` 等 i64 元素运行时；`Array[Int16]`/`Array[UInt16]`/`Array[Byte]`/`Array[Char]` 复用 i32 值数组运行时。
- `Unit` 运行时值用 `getConstPointerNull` 表示；返回 `Unit` 时生成 `ret void`。
- `if` 带 `else`：then/else/merge 基本块，可达分支用 PHI 合并（`join_branches`）；分支中提前 `return` 的不参与 PHI。不带 `else`：then/merge 两块，false 直接跳 merge。
- `&&`/`||`：`rhs`/`merge` 两块 + PHI；LHS 决定结果时直接跳 merge（`&&` 取常量 `false`、 `||` 取常量 `true`），RHS 终止时只剩短路常量参与 PHI。
- `while`/`for`/`for x in`：条件块、体块（`for` 另有 step 块）、merge 块；体/step 结束回边到条件块，body/step 中提前 `return` 时不回边。`for` 的循环变量和 `let mut` 变量用 `alloca` + `store`/`load` 实现，读取一律 load（`mut_env` 覆盖普通 `env`）；内层 `let` 遮蔽同名 `let mut` 时移除 mut 映射。
- `break`/`continue`：降级时维护 `LoopTarget` 栈（`label`/`merge_bb`/`continue_bb`），`break` 无条件分支到目标 merge，`continue` 分支到目标 continue 块（`while`/`for x in` 为条件块，C 风格 `for` 为 step 块）；`LoopTarget` 与 typecheck 的 `LoopCtx` 栈一一对应，内层同名 label 遮蔽外层。`for x in` 的 `continue` 也跳 step（步进 ±1），不是条件块。
- `let mut` 的 `Unit` 绑定不分配 alloca（映射为 null pointer 常量），其余 `Int`/`Bool`/`Array[Int]`/`String` 分配栈槽（`ptr` 类型 alloca 存对象指针）；`TEAssign` 的 `+=` 等先 load 再算术再 store。
- **堆对象**（`Array[T]`/`String`）：IR 中均为 `ptr`，指向 8 字节 `moonbit_object` 头（`rc` + `meta`，与上游 `moonbit-native-runtime` 一致）之后的 payload；`rc` 初始化为 `(1 << 5) | VAL_ARRAY`（值元素数组与 `String`）或 `(1 << 5) | REF_ARRAY`（引用元素数组，`rc` 低 2 位块种类：1 = `VAL_ARRAY`，2 = `REF_ARRAY`，3 = 闭包环境 kind-3），`meta` 为元素/码元个数。`lower_program` 注册无基本块的运行时声明（MoonMIR 当作外部符号，不生成汇编）：`mb_array_make_raw(i32) -> ptr`、`mb_ref_array_make_raw(i32) -> ptr`、`mb_string_make_raw(i32) -> ptr`、`mb_string_concat(ptr, ptr) -> ptr`、`mb_struct_make_raw(i32 layout_id, i32 size) -> ptr`（kind 0，`meta = layout_id << 8`）、`mb_enum_make_raw(i32 layout_id, i32 tag, i32 size) -> ptr`（kind 0，`meta = (layout_id << 8) | tag`）、`mb_closure_make_raw(i32 layout_id, i32 size) -> ptr`（kind 3，`meta = layout_id`）、`mb_alloc_raw(i32) -> ptr`（仅 handler 帧）、`mb_free_raw(ptr) -> void`、`mb_register_layout_drop(i32, ptr) -> void`、`mb_incref(ptr) -> void`、`mb_decref(ptr) -> void`、`mb_abort() -> void`。core 兼容 extern C 入口（见 `object-model-design.md` 2.7）：`mb_print_string`/`mb_println_string(ptr) -> void`、`mb_int_to_string(i32) -> ptr`、`mb_bool_to_string(i32) -> ptr`、`mb_parse_int(ptr) -> i32`、`mb_array_push_int`/`_bool(i32)` / `mb_array_push_ref(ptr)`、`mb_array_append_int`/`_bool`/`_ref`。extern 边界所有权：入口接管调用方的新鲜所有权并内部 decref（`mb_print_*`、`mb_parse_int`），`push`/`append` 分配新对象后返回新鲜所有权 store 回 `let mut` alloca。元素寻址用 `[0 x T]` 数组型 GEP（`GEP(ptr, [0 x i32], [0, idx])`），`length()` 用 `GEP(ptr, i8, [-8])` 回到头再用 `struct { i32, i32 }` 字段 1 读 `meta`——MoonMIR 的 GEP 翻译只支持首下标 0/标量 Imm 与后续 ArrayType/StructType 下标，标量 pointee 的 `[0, idx]` 与 `[-1, 1]` 都会被拒绝。aarch64 上运行时符号同样带 `_` 前缀，`runtime/runtime.c` 用 `__asm__("_mb_*")` 别名声明适配。
- **闭包环境对象**：`mb_closure_make_raw(layout_id, size)` 返回有头 kind-3 RC 对象。环境布局为 `{ ptr fn, 捕获字段... }`（捕获按首次使用顺序；不可变捕获存值类型，`let mut` 捕获存 `ptr` 指回其 alloca）。实现函数首参为环境指针，入口先把各捕获恢复到 body 的 `env`/`mut_env`（可变捕获：`load ptr` 再经指针读写）。调用用 `createCallPtr`（MoonMIR 翻译为 `jalr`/`blr` 间接调用）。闭包符号命名 `<parent>__closure_<id>`：`$` 在 aarch64 GAS 中是操作数分隔符，`adrp` 形式会拼坏，故不用。捕获签名去重为 layout id 并注册偏移表与 `mb_register_layout_drop`；归零时 `mb_drop_closure_env` 按 layout 分派释放计数捕获后用 `mb_decref_shell` 释放外壳。`ResFn` 参与 `is_counted_ty`，与普通堆对象一样 incref/decref。**单线程**：`runtime.c` 全局状态与 `__mb_handler_stack` 无锁，多线程未定义。
- **引用计数回收（树形，首版）**：`mb_decref` 到 0 时释放对象；`REF_ARRAY` 先递归 decref 每个 `void *` 元素再 `free`，嵌套引用数组树形释放。所有权模型：`lower_expr` 返回的每个计数对象值都是**新鲜所有权**（变量读 incref——`let mut` 读 load 后 incref，`env` 读（参数/`let` 绑定）也 incref 绑定值），消费方必须 decref，除非所有权转移到新所有者：数组字面量元素转移给新数组、下标写转移给数组（旧元素 store 后 decref）、调用实参转移给被调用函数（参数作用域在函数返回时 drop）、`let`/`let mut` 绑定转移给绑定作用域、`return`/`resume` 值转移给调用方；`for x in` 的循环变量是数组元素的借用视图，body 内读取时才 incref。struct/enum/array(struct/enum) 的 drop 不再统一走 `mb_decref`：`Lowerer::drop_value` 按类型分派到降级生成的 `mb_drop_<Name>`（struct/enum，枚举按 `meta` tag 分派）、`mb_drop_array_<Elem>`（`Array[struct]`/`Array[enum]`，逐个 `drop_value` 元素后用运行时 `mb_decref_shell` 只释放外壳，避免 `mb_decref` 再次递归 decref 已释放的元素）或 `mb_drop_closure_env`（`ResFn`，按头 `meta` layout id 分派，`rc >> 5 == 1` 时逐字段 drop 计数捕获后用 `mb_decref_shell` 释放外壳）。`mb_drop_<Name>` 先读头 `rc >> 5`，仅当计数恰为 1（即本次 drop 后归零）才 drop 计数字段，然后 `mb_decref` 释放外壳；无计数字段的类型不生成辅助函数，直接 `mb_decref`。字段读 load 后 incref、字段写 load 旧值后 drop 旧值、match 绑定 payload 时 incref 计数字段并入作用域 drop；二元运算的计数字段操作数求值后 drop（`String + String` 拼接除外，`mb_string_concat` 接管两操作数）。`drop_scopes` 栈记录每层 `let`/`let mut` 的计数绑定（不可变 `let` 存 SSA 值，`let mut` 存 alloca 槽、drop 时 load 当前值），作用域正常结束时逆序 drop；`return`/`break`/`continue` 经 `unwind_scopes` 释放被退出的作用域。闭包不可变引用捕获存入环境时 incref，环境对象拥有该引用（闭包体不 decref）；闭包调用后 callee 的新鲜引用在调用返回后释放，`map`/`filter` 的回调引用在循环 merge 块释放一次。纯引用环由 trial-deletion 循环回收（possible-root 登记 + 内部边计数，候选集哈希表 1024 起按 70% 负载翻倍扩容，不再 `abort`，见 `object-model-design.md` 2.2）；`handle` 体内 `return`/`break`/`continue` 提前退出经 `unwind_handles` 恢复处理器栈并释放帧（与 `unwind_scopes` 同模式）；下标越界未定义；**单线程**（`runtime.c` 全局状态无锁）。设计取舍见 `object-model-design.md` 第 2.2 节。
- **effect handler 栈**：全局 `__mb_handler_stack`（`Internal` 链接，初值 null）为链表帧 `{ ptr next, i32 effect_id, i32 op_id, ptr handler_fn }`（`mb_alloc_raw(24)` 分配）。`handle` 把每个子句降级为闭包（`lower_closure`，参数为操作 binder），逐个压帧（`next` 链到上一帧/保存的栈头），在 `handle_body` 块中降级 body，正常完成后恢复栈头、释放每个帧的闭包引用并 `mb_free_raw` 帧块，再跳 `handle_merge`。`raise E.op(...)`（`lower_effect_call`）先求值实参，再用 PHI 搜索循环（`eff_search`/`eff_found`/`eff_next`）从栈头向外按 `effect_id` 匹配（指针判空经 `ptrtoint` + `icmp eq`，因 MoonLLVM `createICmp` 不接受 `ptr`）；命中则加载帧字段 3 的闭包、取字段 0 函数指针、用 `createCallPtr` 以实参调用，返回值即操作结果；未命中调用 `mb_abort` trap 并返回哑值。`resume(v)` 在 typecheck 阶段转为 `TEReturn`，降级为子句闭包的 `ret`。handler 匹配仅按 `effect_id`（`op_id` 仅记录子句位置，不参与匹配），故同一 `handle` 对同一操作只应写一个子句。`handle` 压帧时把保存的栈头与帧指针（SSA 值，定义在压帧块、支配整个 body）记入 `handle_frames` 静态栈；`return`/`break`/`continue` 经 `unwind_handles` 恢复栈头并释放帧（`LoopTarget.handle_depth` 记录循环入口深度），与正常完成路径的 `restore_handle` 共享释放逻辑。#345 的 alloca 槽规避已移除：跨块 SSA 值的存活由 MoonMIR 的 caller-saved 保存/恢复兜底（见“已知限制与偏差”第 1.3 节）。
- `match`：
  - 单个 catch-all case：直接降级 case body（无分支块）。
  - 无 catch-all 的 `Bool`（typecheck 保证已有 `true`/`false`）：比较第一个字面量并直接 `CondBr` 到两个 case 块。
  - 其他情况：每个字面量 case 生成一个 `match_test` 块串联比较，失败落入下一 test 或最后 catch-all case；case 块结束跳 `match_merge` 并用 PHI 合并。
- 函数返回类型为 `Unit` 且 body 未以 `return` 结束时补 `ret void`；`Int`/`Bool` 补 `ret`。
- 汇编由 MoonMIR 生成：riscv64 符号不带前缀（如 `fib:`、`.global fib`）；aarch64 符号带前导下划线（`_fib:`、`.global _fib`），C 驱动用 `extern ... __asm__("_name")` 做 ELF 别名。

## 已知限制与偏差

1. **MoonMIR aarch64 独立 ICmp 的 32 位比较问题（外部依赖，未改 MoonMIR）**
   - 观察：MoonMIR aarch64 后端的独立 `cmp_eq/ne/lt/gt/ge/le` 转换使用 64 位比较而忽略 i32 位宽；aarch64 C ABI 不保证 `int` 参数寄存器的高 32 位为符号扩展值，导致直接用 i32 做独立有符号比较时负参数结果错误（例如 `compare(-5,2)`、`is_positive(-3)`、`compare(-1,-1)` 会错误）。
   - 规避：`lower.mbt` 的 `comparison_operands` 对所有 `Int` 比较操作数先 `createSExt` 成 i64 再创建 ICmp。riscv64/aarch64 均支持 `SExt(32,64)`，且 `assembly_test.mbt` 与端到端测试验证了负值比较结果正确；这不需要改 MoonMIR。
   - 后续方向：若上游 MoonMIR 修复该转换，可去掉此规避并更新汇编断言。
1.2. **MoonMIR aarch64 `loadaddr` 定位符（阻塞性 bug，已修复）**
   - 观察：`loadaddr_mir_to_aarch64` 发射 `adrp rd, label@PAGE` / `add rd, rd, label@PAGEOFF`，这是 Mach-O（macOS）的定位符语法；Linux ELF 的 GNU 汇编器（`aarch64-linux-gnu-gcc`）直接拒绝：`unexpected characters following instruction at operand 2`。闭包环境里的函数指针存取首次触发该路径，`verify_cross.sh` 链接失败。
   - 修复：`MoonMIR/aarch64/Convert.mbt` 改为 Linux ELF 语法 `adrp rd, label` + `add rd, rd, #:lo12:label`（实测可汇编，页基址 + 页内偏移语义等价）。MoonMIR 的 aarch64 白盒测试未对该形式做期望断言，未受影响；`verify_cross.sh` 双架构 81 行通过。
   - 同源副本：`MoonLLVM/aarch64/Convert.mbt` 仍保留 `@PAGE` 形式；`MoonLLVM` 的 aarch64 后端目前无 Linux ELF 汇编消费者，本里程碑按任务约束未动，如需在 Linux 上用它则需同样修复。
1.3. **MoonMIR 干涉图缺 def×live-out 边（潜在缺陷，未触发）**
   - 观察：`MoonMIR/GraphColoring.mbt` 的 `build_interference_graph` 只对每条指令的 `live_in` 成员两两加边，从不加入 `def` 与 `live_out` 成员之间的边。纯粹的干涉图按此构造，两个在同一指令后同时存活的值可能被着上同一颜色，在 `call` 之后互相覆盖。
   - 为什么当前不触发：`live_analysis` 在每条指令的 `live_in` 中已包含定义在前序指令且存活到当前指令的值，同一条指令的 `live_in` 两两加边在多数情况下补上了这对边的干涉关系；且 `PostRA.store_load_caller_saved_registers` 在每个 `call` 前后为 `live_out`/`live_in` 中 caller-saved 寄存器做栈保存/恢复，覆盖了残余的跨调用存活。#345 的 `handle` restore 路径去掉 alloca 槽规避后，`saved_head`/`frame` 直接以 SSA 值跨块存活，双架构实跑 161 行全部与手算一致（含多帧、五次 dispatch 后提前 `return` 的压测），证明当前 IR 形态（压帧块支配所有退出块）下后端行为正确。
   - 结论与后续：这是 MoonMIR 干涉图构造的潜在缺陷，不是 frontend 的 SSA 支配/phi 形态问题；按约束未改子仓库，单独报告给协调者起草 PR。修复方向是在 `build_interference_graph` 中为每条指令的每个 `def` 与 `live_out` 成员加边（排除 `def` 本身）。
2. **逻辑运算符短路（已实现）**：`&&`/`||` 用 `rhs`/`merge` 基本块 + PHI 短路；RHS 只在 LHS 未决定结果时求值（见降级约定）。
3. **match 限制**：已支持 `Int`/`Bool` 字面量模式、enum 构造器模式、元组模式与数组字面量模式（含 `..` 余部）、嵌套组合与 `if <expr>` guard（guard 失败继续下一 case；无 guard 时 catch-all 必须最后且不允许重复字面量）；`Int` match 必须显式 catch-all，`Bool` 必须覆盖两字面量或 catch-all，元组/数组 scrutinee 必须以未带 guard 的 catch-all 收尾；仍拒绝区间/或/记录/map/别名/类型标注/字符串模式与 `String`/`Bytes`/`Float`/`Double`/`Unit`/函数 scrutinee。
4. **类型与对象模型**：`Int`/`Bool`/`Unit`/`Array[T]`（元素为 `Int`/`Bool`/`String`/`Array[...]` 任意嵌套，或命名 `struct`/`enum`）、`String`、泛型函数单态化、闭包/函数值已支持；引用计数回收为树形 RC + trial-deletion 循环回收（`mb_incref`/`mb_decref` + `drop_scopes` 作用域 drop，`REF_ARRAY` 递归释放；decref 后仍 > 0 的 cycle-capable 对象登记 possible root，`mb_collect_cycles()` 按内部边计数回收纯环，`mb_flush_cycles()` 收尾，见 `object-model-design.md` 2.2）；闭包环境是有头 kind-3 RC 对象，`ResFn` 参与引用计数，归零时 `mb_drop_closure_env` 释放计数捕获；候选集哈希表 1024 起按 70% 负载翻倍扩容，不再因超限 `abort`；**单线程**（`runtime.c` 的全局状态与 `__mb_handler_stack` 无锁，多线程未定义）；函数类型元素（`Array[(Int) -> Int]` 等）已支持（kind-3 闭包环境作 `REF_ARRAY` 元素，`fs[i](x)` / `for f in fs` / `push` / 下标写均可）；借用/async/FFI 仍不支持；元组（arity >= 2）已支持（见类型与函数签名节）；struct 字段与 enum variant 参数支持 `String`/`Array[...]`（任意嵌套）、命名 `struct`/`enum` 与函数类型（kind-3 闭包环境，`h.f(5)` 字段调用与 `match` 绑定后调用均可），以及泛型 `struct Box[T]`/`enum Wrapper[T]` 的类型参数 `T`（实例化由字面量/构造实参值类型或上下文期望类型推断，每个实参组合物化为 `Box__Int` 等具体声明）；内置泛型 `Option[T]`（`Some(T)`/`None`）以同一单态化路径支持，实例名 `Option__Int`/`Option__String`/`Option__Array__Int`/`Option__Option__Int`，无参 `None` 从调用实参/`let mut` 注解/`if`·`match` 分支/`Array` 首元素等上下文期望类型推断，嵌套 `Some(None)` 按期望实例的类型实参拆解引导；用户声明同名 `Option` 或 `Some`/`None` variant 拒绝（variant 名全局唯一）；计数字段释放由降级生成的 `mb_drop_<Name>`/`mb_drop_array_<Elem>` 辅助函数处理（先判 `rc >> 5 == 1` 再递归 drop 字段，见降级约定）；泛型 trait 方法与单约束 `[T : Trait]` 已支持（约束检查只探测该 trait 是否有任一方法 impl，不逐方法核对），trait 无继承，静态分发；parser 0.4.10 不支持 `trait T[A]` 声明形式与 impl 级量化（见下）；没有顶层常量/test、import/using。下标越界未定义；详见 `object-model-design.md`。
4.6. **core 兼容第一步限制**：`println`/`print` 仅 `Int`/`Bool`/`String`（无 `Show` trait，数组/函数值拒绝）；`to_string` 仅 `Int`/`Bool`/`String`（radix 10）；`parse_int` 仅十进制（允许前导 `-`，无下划线/进制前缀），非法输入 trap 而非返回 `Error`；`push`/`append` 要求 `let mut` 接收者且每次分配新对象（无容量缓存）；`map`/`filter` 的回调只能是单参闭包，回调内 `break`/`continue` 拒绝（循环由 lowering 生成，不在 `LoopCtx` 栈上）。第二批高频 API 已接入：`Array::get`（`Option[T]`，越界 `None`）、`Array::set`（`let mut`、越界 trap）、`Array::contains`（仅 `Int`/`Bool`/`String` 元素）、`Array::slice`（新鲜拷贝，非 core 的 `ArrayView`）、`String::contains`、`String::substring`（UTF-16 码元，越界 trap）。第三批 String API 已接入：`String::find`（`Option[Int]`；`index_of` 为别名拼写）、`String::split`（收集为 `Array[String]`，非 core 的 `Iter[StringView]`）、`String::trim`（物化为新鲜 `String`，非 core 的 `StringView`，`chars~` 缺省 `"\t\n\r "`）、`String::to_lower`/`to_upper`（仅 ASCII）。第四批 Array API 已接入：`Array::rev`/`rev_in_place`（core 拼写，无 `reverse`）、`Array::sort`（`let mut`、仅有序标量、原地插入排序，`sort_by`/`sort_by_key` 未接入）、`Array::copy`、前端扩展 `contains_all`（core 无此方法）与 `concat`（core 无此方法，近似拼写为 `+`/`append`）。全 `core`（Map、更多 String 方法等）未接入。
4.5. **effect 子集限制**：parser 0.4.10 根本没有 `effect`/`handle`/`resume` 语法（仅 `raise` error 关键字与 `noraise`/`raise` 注解），故全部依赖 `effects_preprocess.mbt` 源码预处理；预处理为文本扫描（字符串/注释感知），不支持 `effect` 声明嵌套在函数体内、多行子句分隔符以外的写法（子句按顶层 `;` 分隔）。签名类型只支持 `Int`/`Bool`/`Unit`/`String`（无 `Array`/`Array[T]`/函数类型/泛型）。模型为同步单次 resume：`resume(v)` 即子句闭包 `return v`，handler 返回不 resume 时其返回值直接作为操作结果；不支持多值/多次 resume、stackful continuation、操作参数捕获的栈帧快照、以及 handler 子句体内对同一 effect 的递归 raise（会重入当前帧）。无 handler 时 trap（`mb_abort`）。同一 `handle` 中重复写同一操作的多个子句不被拒绝（匹配只看 `effect_id`，取最内帧）；`handle` 体内 `return`/`break`/`continue` 提前退出经 `unwind_handles` 恢复 `__mb_handler_stack` 并释放帧（见 `lower_handle`）；`raise` 仅语句位置/块末/`let _ = raise` 可用，其余位置用裸 `E.op(...)`。`handle` 在函数实参/闭包体内、泛型函数体内的工作未单独端到端验证（dispatch 走全局栈，原则上可用但未覆盖测试）。
5. **循环与可变的边界**：`while`、C 风格 `for` 与 `for x in`（整数范围与 `Array[Int]`/`Array[Bool]` 迭代）均支持，`break`/`continue` 含 label；集合/`String` 迭代仍拒绝；`while ... else`、`for ... else` 拒绝（`while ... else` 在 parser 阶段即 parse error）；`label~: { ... }` 普通块的 label 不可被 `break`/`continue` 引用。`let mut` 支持 `Int`/`Bool`/`Unit`/`Array[Int]`/`Array[Bool]`/`String`，类型由初值推断，注解参与推断：`let mut xs : Array[T] = []` 从注解取元素类型（空数组字面量不再报错），非空初值时注解仍严格校验；赋值只允许写 `let mut`/`for` 变量，`+=` 等增量赋值只支持 `Int`；没有字段访问。闭包可捕获 `let mut` 变量（按 alloca 指针共享），但不支持递归闭包与闭包捕获自身。
5. **整数运算边界**：`Int` 为 i32；`/` 和 `%` 是有符号 `SDiv`/`SRem`，C/LLVM 语义下除零/溢出边界依赖后端（除零未定义/可能触发 SIGFPE）；`+ - *` 不做溢出检查。
6. **Unit 参数 ABI**：函数签名里 `Unit` 参数降为 `ptr`，C 驱动传 `NULL`/`void *`；函数体内参数环境映射为 null pointer，不读取实参寄存器。C 调用方必须按此约定传参（当前 `unit_arg` 测试即如此）。
7. **aarch64 符号前缀**：MoonMIR 生成的 aarch64 函数符号带 `_`，riscv64 不带；C 驱动以 `__asm__` 别名适配。若未来修改 ABI/符号命名，需同步 `c/main.c`。
8. **parser 语法边界**：上游 parser 决定可接受语法；例如顶层自由表达式在 parser 阶段即 parse error，`const` 被归入 `TopLetDef` 并报 `top-level let bindings are not supported...`；一元 `+x` 被 parser 规范化为内部函数调用 `~+`，提取器显式映射为 `SUn("+", ...)` 并由 typecheck/lower 恒等处理。
9. **依赖版本警告**：workspace 本地 MoonLLVM `0.1.15` 覆盖 MoonMIR 的 `0.1.18` 依赖要求，`moon` 会打印版本覆盖 Warning，但构建使用本地副本，行为正常；未改任何 fork 的 `moon.mod`。

## 测试与验证

在 workspace 根 `/home/chuang/moonbit-native`：

```sh
moon check --target native
moon test --target native -p wzzc-dev/frontend
moon run --target native frontend/cmd/main
bash frontend/verify_cross.sh
```

当前基线（本机工具链 `moon 0.1.20261126`）：

- parser 验证：`moon add moonbitlang/parser` 后 `parse_smoke_test` 通过，`parse_string` 返回 1 个 impl、0 个 report；parser 无需适配即可编译、解析子集源码。
- frontend 包测试：220/220 通过（workspace 全量 566/566）。
- 端到端：`verify_cross.sh` 用 gcc 交叉汇编/静态链接（连 `runtime/runtime.c`）并用 qemu 运行 riscv64 与 aarch64，两架构输出均与 `c/expected.txt` 的 416 行手工计算一致（原 367 行不回退；新增 String 操作用例 49 行覆盖 `find`/`index_of` 的命中/未找到/空针/针长超串/空串/首命中、`split` 的普通/未找到/连续/首尾分隔符/多字符分隔符/空分隔符/空串/astral 片段长度、`trim` 的默认空白集/`chars~`/全裁/空串/无操作/内部空白保留以及 `to_lower`/`to_upper` 的 ASCII 折叠与 astral 长度保持）。
- 测试覆盖对照：

| 子集特性 | IR/诊断测试 | 汇编测试 | E2E |
| --- | --- | --- | --- |
| 解析 smoke | `parse_smoke_test.mbt` | — | — |
| 字面量、let/遮蔽、丢弃、签名/Unit | `basic_test.mbt` | `assembly_test.mbt`（Unit ABI） | `fib`, `arithmetic`, `echo_unit`, `unit_arg` |
| 算术、比较、逻辑、一元 | `ops_test.mbt` | `assembly_test.mbt`（算术/符号比较/Bool ops） | `arithmetic`, `negate`, `compare`, `different_only`, `is_positive` |
| 调用、递归、混合 Bool/Unit 参数 | `calls_test.mbt` | `assembly_test.mbt`（fib、Unit 调用） | `fib`, `bool_match`, `classify` |
| `if`/`match`/return/序列/Never | `control_test.mbt` | `assembly_test.mbt`（Int/Bool match、PHI 分支） | `fib`, `classify`, `bool_match`, `maybe_bump` |
| `while`/`for`/`let mut`/赋值/`&&`/`\|\|` 短路 | `loops_test.mbt`（IR 结构、alloca/load/store、短路 RHS 调用只在 rhs 块、RHS `return` 合并） | `assembly_test.mbt`（while/for 栈槽与回边、短路分支） | `sum_to`, `sum_range`, `count_down`, `short_circuit_probe`, `recursive_rhs` |
| `for x in` 整数范围 / `break`/`continue`/label / 一元 `+` | `control2_test.mbt`（`for_each_*` 四块、break→merge、continue→cond/step、label 跳外层、一元 `+` 恒等） | `assembly_test.mbt`（`for_each_cond_` 回边、`while_merge_`/`while_cond_` 分支） | `range_sum`, `range_sum_inclusive`, `range_count`, `range_down`, `range_down_exclusive`, `capped_sum`, `outer_break`, `outer_continue`, `unary_plus` |
| break/continue/for-in 负例 | `control2_negative_test.mbt`（循环外、未知 label、值参数、多模式、init/continue、非范围、Bool 界、一元 `+` 非 Int） | — | — |
| `Array[T]`/`String` 对象模型 | `objects_test.mbt`（运行时调用、GEP 寻址、头 `meta` 读取、数组迭代四块） | `objects_test.mbt`（riscv64 `call mb_*` / aarch64 `bl _mb_*`） | `array_literal_sum`, `array_index_assign`, `array_length`, `array_for_in_sum`, `array_make_and_sum`, `string_length`, `string_concat_length`, `string_literal_length` |
| 数组/字符串负例 | `objects_negative_test.mbt`（元素/下标/值类型、`.length()` 误用、拼接类型、迭代可变、转义错误、spread/切片/插值） | — | — |
| 引用元素数组与引用计数回收 | `refcount_test.mbt`（`mb_ref_array_make_raw`、下标读/写 incref/decref 顺序、`let mut` 重赋值 decref、`for x in Array[String]` 每轮 incref/decref、混合类型字面量/错误类型下标写/aug-assign 拒绝） | — | `string_array_total_length`, `nested_array_sum`, `deep_array_sum`, `string_array_first_length`, `string_array_replace_first`, `string_concat_drop`, `make_string_array_drop`, `nested_drop`, `return_and_drop`, `mb_live_count()=0` |
| 泛型单态化 | `generics_test.mbt`（`id__Int`/`id__Bool`/`head__Int`/`head__Bool`、`first_of` 双参、未调用泛型不生成代码、推断失败诊断） | `generics_test.mbt`（riscv64 `.global head__Int` / aarch64 `.global _head__Bool`） | `identity_*`, `first_*`, `pair_head_*`, `first_of_or` |
| 闭包与高阶调用 | `closures_test.mbt`（环境对象 `mb_closure_make_raw`、字段 0 函数指针存取、`createCallPtr` 间接调用、按值/按 alloca 指针捕获、返回函数值、计数捕获 RC 释放、类型错误诊断） | `closures_test.mbt`（riscv64 `jalr` / aarch64 `blr`） | `adder_result`, `adder_twice`, `apply_twice_*`, `mutable_counter`, `counter_with_param`, `curried`, `discard_closures`, `discard_greeters`, `discard_nested_closures` |
| effect 声明 / `handle` / `raise` / `resume` | `effects_test.mbt`（handler 帧与 `__mb_handler_stack`、带返回值 resume、未知 effect/操作与子句外 `resume` 诊断） | `effects_test.mbt`（riscv64/aarch64 `__mb_handler_stack`） | `ask_once`, `ask_twice`, `ask_fallback`, `ask_nested` |
| 失败诊断与边界拒绝 | `negative_test.mbt`（parser/extraction/typecheck） | — | — |
| 整数宽度 `Int64`/`UInt`/`UInt64`/`Int16`/`UInt16`（含 `Int32`/`UInt32` 别名） | `int_types_test.mbt`（i64/i32 容器 IR、回绕/截断朝零/无符号除法运行时调用、移位屏蔽、16 位归一化、混宽度与 `Int8` 拒绝、整数 match 字面量） | `int_types_test.mbt`（riscv64/aarch64 `mb_udiv32` 符号） | `i64_*`, `uint_*`, `uint64_*`, `int16_*`, `uint16_*`, `big_counter_*`, `int32_alias`, `mb_live_count()=0` |
| 浮点 `Float`/`Double` | `float_types_test.mbt`（`float`/`double` IR、`fadd`/`fsub`/`fmul`/`fdiv`/`frem` 经 `mb_fmod*`、`fcmp` 有序谓词、`fneg`、常量收窄、增量赋值、浮点数组 `mb_array_make_raw_float`/`_double` 与 `push`、混类型/移位/位运算/浮点 `match`/`parse_float` 拒绝） | `float_types_test.mbt`（riscv64 `fadd.s`/`fadd.d`/`flt.d`、aarch64 `fadd s`/`fadd d`/`fcmp`） | `float_*`, `double_*`, `mb_live_count()=0` |
| `Byte` / `Bytes` | `byte_bytes_test.mbt`（`and 255` 归一化、字面量解码与 `to_byte` 截断、无符号比较谓词、`i8` 载荷寻址与 `zext`、`mb_bytes_make_raw`/`mb_bytes_concat`、负长 `Bytes::make`、`get` 的 `Option[Byte]`、形状拒绝） | `byte_bytes_test.mbt`（riscv64/aarch64 `mb_bytes_concat` 符号） | `byte_*`, `bytes_*`, `string_to_bytes_*`, `mb_live_count()=0` |
| `Char` | `char_test.mbt`（字面量解码 ASCII/BMP/astral 与 `\u{...}`/`\xHH` 转义、无符号比较谓词、`to_string` 的 BMP 单码元与 astral 代理对、`to_int`/`to_uint` 恒等、`to_char` 的 `Option[Char]` 与标量有效性分支、算术与代理区/超界拒绝、字面量 `match` 模式、`Array[Char]`） | `char_test.mbt`（`mb_string_make_raw`/`mb_enum_make_raw` 符号） | `char_*`, `int_to_char_*`, `uint_to_char`, `byte_to_char`, `mb_live_count()=0` |
| core 兼容：`println`/`print`、`to_string`、`parse_int`、`Array::push`/`append`/`map`/`filter`、`Array::get`/`set`/`contains`/`slice`、`String::contains`/`substring` | `core_test.mbt`（extern 调用 `mb_print_*`/`mb_int_to_string`/`mb_parse_int`/`mb_array_push_*`/`mb_array_append_*`、map/filter 索引循环与间接调用、get/set/contains/slice/substring 循环与 trap、接收者/实参/回调形状拒绝） | `core_test.mbt`（riscv64 `call mb_*` / aarch64 `bl _mb_*`、`jalr`/`blr`） | `int_to_string_*`, `bool_to_string_len`, `string_to_string_len`, `parse_int_*`, `push_*`, `append_*`, `map_*`, `filter_*`, `println_*`, `print_int`, `array_get_*`, `array_set_*`, `array_contains_*`, `array_slice_*`, `string_contains_*`, `string_substring_*`, `mb_live_count()=0` |
| `String::find`/`index_of`、`split`、`trim`、`to_lower`/`to_upper` | `string_ops_test.mbt`（`mb_string_index_of` + `Option[Int]` 单态化、`mb_string_split`/`mb_string_trim`/`mb_string_case_fold` 调用、接收者/实参/标注形状拒绝） | `string_ops_test.mbt`（riscv64/aarch64 双架构汇编可生成） | `string_find_*`, `string_index_of_alias`, `string_split_*`, `string_trim_*`, `string_to_lower_*`, `string_to_upper_*`, `mb_live_count()=0` |
| MoonMIR 两后端符号/ABI | — | `assembly_test.mbt`（riscv64 与 aarch64） | `verify_cross.sh` 交叉运行 |

## 扩展指南

按“先提取、再类型检查、再降级、最后后端测试/端到端”的顺序增量扩展：

1. **扩展子集 AST（`ast.mbt`）**
   - 在 `Ty`/`SubPattern`/`SubExpr`/`SubFunc` 增加节点；在 `extract_type`/`extract_pattern`/`extract_expr`/`extract_fun`/`extract_program` 的对应 `@syntax` 分支填充。
   - 对仍不支持的语法分支用 `raise error_at(loc, "...")` 给出清晰拒绝消息，并在 `negative_test.mbt` 加 `expect_failure` 断言；这样不会把不支持节点误降级。
   - parser 内部规范化（如 `~+`）需要在提取阶段显式识别或映射。
2. **扩展类型检查（`typecheck.mbt`）**
   - 增加 `ResTy`/`TeKind`/`TypedExpr` 变体与 `check_expr` 规则；明确哪些位置用 `expect_strict`（拒绝 `Never`），哪些用 `expect_loose`（允许 `Never`）。
   - 新运算/模式/调用规则要补充参数类型、重复/不可达/exhaustiveness 检查；错误消息尽量带上下文名称，便于 `negative_test.mbt` 断言。
3. **扩展降级（`lower.mbt`）**
   - 增加 `Lowerer::lower_expr` 分支及需要值时的 `lower_as_value`/`lower_as_value_opt` 处理；为新 IR 类型准备 `@IR.Type`。
   - 控制流特性用 `add_block`、`createCondBr`/`createBr`、`join_branches` + PHI；注意已 `return` 的死块不能再插入指令（`block_terminated`）。
   - `&&`/`||` 短路与循环已按 `rhs`/`merge` 与 cond/body/step/merge 基本块 + PHI + alloca 实现；后续控制流特性仍需注意 `block_terminated` 与 PHI 入边处理。
   - 涉及 GC 对象（String/Array/struct/enum/元组/Option/闭包）时先设计内存布局、分配器与运行时，不应假设现有指针/Unit 约定能直接复用。
   - 若改 `Unit` 参数/符号 ABI，必须同步 C 驱动与 `verify_cross.sh`；若发现 MoonMIR 阻塞 bug，按任务边界单独报告，不直接修改 MoonMIR。
4. **后端与端到端验证**
   - 每个新 lowering 在 `assembly_test.mbt` 中同时断言 riscv64（无下划线）与 aarch64（`_name`）汇编结构；关注 MoonMIR 对 i32/i64 比较、分支融合、DCE（未使用纯表达式可能被消除）和寄存器分配差异。
   - 若新特性影响端到端结果，扩充 `examples.mbt`、`c/main.c`、`c/expected.txt`，运行 `bash frontend/verify_cross.sh` 验证两架构与 qemu 结果。
5. **文档与基线**
   - 更新 `README.md` 子集表/限制/ABI，并把里程碑追加到仓库 `NOTES.md`；保持 `moon check --target native` 与 `moon test --target native -p wzzc-dev/frontend` 全绿。

### 建议的后续优先级

1. `String` 迭代与字符串索引/比较。
2. `label~: { ... }` 普通块的 `break label~`（当前 label 只对循环生效）。
3. 轻量聚合/对象特性（如元组/Option/小 struct）需要先定内存布局与 ABI，再逐项扩展，不与当前标量+`Array[Int]`/`String` 管线混在一起。
4. 向上游 MoonMIR 报告并跟踪 aarch64 独立 i32 ICmp 比较问题；修复落地后可评审是否移除前端 i64 符号扩展规避。

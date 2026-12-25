# moonbit-native 本地化记录

工作区：`/home/chuang/moonbit-native`，`moon.work` 成员为 `./MoonMIR`、`./MoonLLVM`、`./either`、`./demo`、`./frontend`。
本地环境：`moon 0.1.20261126`，无 LLVM 工具链；各 fork 的 `moon.mod` 模块名、版本和依赖声明均未改动。
`moon -C MoonMIR tree` 确认本地 member 覆盖同名 registry 包（`MoonLLVM@0.1.15 (local ...)` 覆盖 MoonMIR 的 `0.1.18` 依赖要求，`either@0.1.3 (local ...)`）；moon 输出版本覆盖 Warning，构建实际使用 workspace 本地副本。

## MoonLLVM

fork HEAD `c544958` 在 `moon 0.1.20261126` + `MOON_WORK=off` 下并不绿：`moon test` 报 54 处 `Error [4015]`（`&Type` 等 trait 对象上的 `to_string`/`getBitWidth` 等 impl 方法未 promote 就 dot-call），另有 268 条 warning。

修复方式：上游未合并分支 `codex/current-toolchain-warnings-20261030` 的提交 `8ed9dd3`（相对 fork master ahead 1 / behind 0）已包含这些适配，直接 cherry-pick 为 `4660ff9`，没有手改 54 处 extend。之后当前工具链的 `moon fmt` / `moon info` 仍产生格式化与生成接口更新，按规范单独提交：

- `4660ff9 Preserve LLVM formatting while resolving current toolchain warnings`（cherry-pick upstream `8ed9dd3`）
- `2f4ad4c chore: apply moon fmt for current toolchain`（41 个 `.mbt`，仅 `derive(...)` → `#derive(...)` 等格式变化）
- `e354751 chore: refresh generated package interfaces with moon info`（6 个 `.mbti` 生成文件）

验收（`MOON_WORK=off`，与 CI 一致）：`moon check --target all --deny-warn --warn-list '-20-27'` 0 错误；`moon info --target all` 后 `git diff --exit-code` 0；`moon fmt` 后 `git diff --exit-code` 0；`moon test --target all --deny-warn --warn-list '-20-27'` 与 `--release` 均为 299/299（wasm、wasm-gc、js、native 四目标）。

## MoonMIR

fork HEAD `ca528b4` 原本 21 处编译错误（`moon test` 复现），实际分三类，并非全是 MoonLLVM 0.1.18 API drift：

1. **Deque 缺 import（13 处）**
   - `GraphColoring.mbt` 189/190/197/206/224/235/278（7 处）
   - `GraphColoring_wbtest.mbt` 7/8/9（3 处）
   - `LiveAnalysis.mbt` 2 与 7（两处，共 3 处）
   - 原因：`LiveAnalysis.mbt` 已用 `using @deque {type Deque}`，但 `moon.pkg` 未声明 `moonbitlang/core/deque`；`moonbitlang/x@0.5.6` 已不再提供 deque 包，别名无法解析。
   - 修复：在 `MoonMIR/moon.pkg` 增加 `"moonbitlang/core/deque"`，未改任何使用处；`using` 为包级生效。提交 `01a34eb fix: import moonbitlang/core/deque for current toolchain`。

2. **MoonLLVM 0.1.18 Value trait 方法需显式调用（6 处）**
   - `Function.mbt:253` `gv.getName()` → `@IR.Value::getName(gv)`
   - `IRTranslate.mbt:469` `llvm_inst.user_empty()` / `llvm_inst.asValueEnum()` → `@IR.Value::user_empty(...)` / `@IR.Value::asValueEnum(...)`
   - `IRTranslate.mbt:472` `llvm_inst.getType()` → `@IR.Value::getType(...)`
   - `IRTranslate.mbt:1127` `inst_users[0].asValueEnum()` → `@IR.Value::asValueEnum(...)`
   - `IRTranslate.mbt:1396` `cmp_users[0].asValueEnum()` → `@IR.Value::asValueEnum(...)`
   - 原因：当前工具链不允许对 trait 对象 dot-call 未显式 `extend` promote 的 impl 方法。
   - 修复：改为显式 `@IR.Value::method(...)` 调用，行为不变。提交 `9e5e2c7 fix: call Value methods explicitly for MoonLLVM 0.1.18 API`。

3. **cascade 返回值不能隐式忽略（2 处）**
   - `GraphColoring.mbt:97` `self..add_node(node1)..add_node(node2)` → `ignore(...)`
   - `IRTranslate.mbt:2125` `minsts..push(inst1)..push(inst2)` → `ignore(...)`
   - 原因：当前工具链 `Error [4139]`，cascade 返回接收者值不能隐式丢弃。
   - 修复：显式 `ignore(...)`，行为不变。提交 `7b27e60 fix: explicitly ignore cascade results for current toolchain`。

4. **`moon check` 额外暴露的 pipeline 部分应用语法（2 处，不在原 21 中）**
   - `aarch64/Compile.mbt:9` 与 `riscv64/Compile.mbt:9`：`... |> &Logger::write_string(logger, _)`，当前工具链已移除该语法（`Error [3002]`）。
   - 修复为 `|> str => { &Logger::write_string(logger, str) }`。提交 `5238f00 fix: migrate pipeline partial application syntax for current toolchain`。

5. **格式化 / 生成接口单独提交**
   - `9340123 chore: apply moon fmt for current toolchain`（7 个 `.mbt`，`derive(...)` → `#derive(...)` 等，纯格式）
   - `eac3963 chore: refresh generated package interfaces with moon info`（3 个 `.mbti`）

验收（workspace 模式，从 MoonMIR 目录/根目录）：`moon check --target all` 0 错误（141 warnings，均为现有 deprecated 警告）；`moon test --target all` 四目标各 345/345（MoonMIR 343 + demo 2，workspace 默认运行 345）；`moon fmt` 后 diff 0；`moon info --target all` 后 diff 0。工作区根目录 `moon test` 与 `moon test --target all` 均 345/345，EXIT 0。

## either

fork HEAD `3795d9d Fix MoonBit RC1 warnings`，与 upstream master 一致，无需修改；`fix/toolchain-compat` 分支已在本地创建（指向 `3795d9d`，无新提交）。
验收（`MOON_WORK=off` 隔离，按 CI）：`moon check --deny-warn` 0 错误；`moon info --target all` 与 `moon fmt` 后 diff 0；`moon test --target all` 四目标各 39/39。workspace 模式 `moon test --target all -p Kaida-Amethyst/either` 也是 39/39。

## 阶段 3 demo 验证

- `moon new demo` 创建 `wzzc-dev/demo`（`preferred_target = "wasm"` 保持默认），模板结构为根库包 + `cmd/main` 可执行包。
- `demo/moon.mod` 声明 `Kaida-Amethyst/MoonLLVM@0.1.15`、`Kaida-Amethyst/MoonMIR@0.1.0`（当前 moon 要求 `import` 必须是带版本 registry 形式且必须被包含模块导入；实际解析由 workspace member 覆盖，`moon -C demo tree` 显示两个依赖均为 local workspace member）。未修改任何 fork 的 `moon.mod`。
- `demo/demo.mbt` 用 MoonLLVM `Context::new/createBuilder/getInt32Ty/getFunctionType/addFunction/addBasicBlock/getArg/setName/createAdd/createRet` 构建 `i32 add(i32, i32)` IR；`riscv64_add_assembly()` 调 `@riscv64.compile(mod)`，`aarch64_add_assembly()` 调 `@aarch64.compile(mod)`。
- `demo/cmd/main/main.mbt` 打印两段汇编（带 `===== RISCV64 =====` / `===== AARCH64 =====` 分隔）。
- `demo/verify_cross.sh`：`moon run --target native demo/cmd/main` → 拆成 `demo/asm/add_riscv64.s` 与 `demo/asm/add_aarch64.s` →
  - `riscv64-linux-gnu-gcc -c demo/asm/add_riscv64.s -o demo/_build/cross/add_riscv64.o`
  - `aarch64-linux-gnu-gcc -c demo/asm/add_aarch64.s -o demo/_build/cross/add_aarch64.o`
  - `riscv64-linux-gnu-gcc -static demo/c/main.c demo/_build/cross/add_riscv64.o -o demo/_build/cross/add_riscv64`
  - `aarch64-linux-gnu-gcc -static demo/c/main.c demo/_build/cross/add_aarch64.o -o demo/_build/cross/add_aarch64`
  - `qemu-riscv64-static demo/_build/cross/add_riscv64` 与 `qemu-aarch64-static demo/_build/cross/add_aarch64`
- 生成汇编：
  - riscv64：`.global add`；`add:`；`addw a0, a0, a1`；`ret`
  - aarch64：`.global _add`；`_add:`；`add w0, w0, w1`；`sxtw x0, w0`；`ret`
- C 侧 `demo/c/main.c` 的 `main` 调用 `add(40, 2)` 并 `printf("%d\n", result)`；由于 MoonMIR 在本轮 aarch64 输出符号带前导下划线，C 侧用 `extern int add(int, int) __asm__("_add");` 做 ELF 符号别名，未修改生成的 `.s`。
- 实际运行输出：`riscv64 add(40, 2) -> 42`，`aarch64 add(40, 2) -> 42`，脚本两次 `test = 42` 均通过（退出码 0）。
- demo 测试：`moon test --target all -p wzzc-dev/demo` 四目标各 2/2。

## 偏差与说明

- MoonLLVM 不是手工逐处修 54 处错误，而是 cherry-pick 上游已有未合并修复提交 `8ed9dd3`（`4660ff9`），随后按当前工具链补 fmt/info 两个单独 commit。
- 原 21 处错误并非全部为 MoonLLVM 0.1.18 API drift：实为 13 处 Deque import、6 处 Value 显式调用、2 处 implicit ignore；另有 `moon check` 额外 2 处 pipeline 语法错误。均已按错误类分 commit，不混入语义/风格改动。
- workspace 模式在根目录运行 `moon test` / `moon test --target all` 实际统计 345 个测试（MoonMIR 343 + demo 2）；MoonLLVM 299、either 39 需按 package 或 `MOON_WORK=off` 单独运行，均全绿。
- 未做 x86_64 后端；未发布 registry 包；未创建 PR。

## 上游 PR 建议（每仓库一个 PR，未创建）

- **MoonMIR**：PR 源分支 `fix/toolchain-compat`（`01a34eb..eac3963`），主题为适配当前 MoonBit 工具链与 MoonLLVM 0.1.18。建议拆成/说明四类：`moonbitlang/core/deque` 导入、`@IR.Value::...` 显式调用、`ignore(...)` cascade 结果、移除 pipeline 部分应用语法；另附 `moon fmt` 与 `moon info` 两个独立 commit。合并前上游 CI 若用 registry `MoonLLVM@0.1.18` 应能通过；本地 workspace 仅以 0.1.15 member 覆盖并产生版本 Warning，未改 `moon.mod`。
- **MoonLLVM**：PR 源分支 `fix/toolchain-compat`（`4660ff9`、`2f4ad4c`、`e354751`）。`4660ff9` 是上游分支 `codex/current-toolchain-warnings-20261030` 提交 `8ed9dd3` 的 cherry-pick；上游可直接合并该分支后再合入 `2f4ad4c`/`e354751` 以通过当前 `moon fmt`/`moon info` 检查。CI 已按 `MOON_WORK=off` 验证全绿（含 release 测试）。
- **either**：`fix/toolchain-compat` 分支内容与 upstream master 同为 `3795d9d`，无新增改动，不需要上游 PR；fork 分支可按规范推送以便留档。

## 阶段 4 frontend 里程碑（wzzc-dev/frontend）

### 模块与管线

- `moon new frontend` 创建 `wzzc-dev/frontend@0.1.0`，`moon.work` 追加 `./frontend` member；`frontend/moon.mod` 导入 `Kaida-Amethyst/MoonLLVM@0.1.15`、`Kaida-Amethyst/MoonMIR@0.1.0`、`moonbitlang/lexer@0.4.5`、`moonbitlang/parser@0.4.10`；`readme` 指向 `README.md`；未改任何 fork 的 `moon.mod`/模块名/版本。
- 管线：`ast.mbt` 用 `moonbitlang/parser::parse_string` 提取子集 AST（带位置拒绝不支持节点）→ `typecheck.mbt` 最小检查 → `lower.mbt` 生成 MoonLLVM `@IR.Module` → `compile.mbt` 暴露 `compile_ir`、`riscv64_assembly`、`aarch64_assembly`；`cmd/main/main.mbt` 打印 IR/RISCV64/AARCH64。
- parser 验证：`moon add moonbitlang/parser` 后 `frontend/parse_smoke_test.mbt` 通过：`parse_string` 返回 1 个 impl、0 个 reports；当前工具链 `moon 0.1.20261126` + `moonc v1.0.0-rc1+3c0520448` 下 parser 无需适配即可编译解析。MiniMoonbit2025 用 `gh api .../tarball` 解包仅作参考（`/tmp/minimoonbit-ref`），未复制代码。

### 子集覆盖（v1）

- 顶层/函数：仅顶层 `fn`；参数类型 `Int`/`Bool`/`Unit`（必须显式标注、不能 `_`/重复/具名/可选），返回类型可省略按 `Unit`；拒绝 test/let/const/type/enum/trait/impl/import/using、方法、async、nocancel、noraise、错误类型、泛型、属性、where、extern/declare、闭包等。
- 类型：`Int`（i32）、`Bool`（i1）、`Unit`（返回 `void`、参数 `ptr`）；拒绝 String/Array/Option/元组/箭头/Any/对象/泛型类型。
- 表达式：整数（十进制/负/十六进制经 `@string.parse_int`）、Bool、`()`、变量/参数、`let x = e` / `let _ = e`（可遮蔽，RHS 不能 Never，Unit 可绑定）、`+ - * / %`（有符号 SDiv/SRem）、`< <= > >=`、`== !=`（Int/Bool）、`&& ||`（Bool，无短路）、一元 `!`/`-`（拒绝一元 `+`）、`if`（带/不带 else）、`match`（Int/Bool scrutinee，仅整数/布尔字面量/`_`/绑定 catch-all，catch-all 必须最后，Bool 覆盖两字面量或 catch-all，Int 必须 catch-all）、直接顶层调用（预收集签名支持前向/递归；位置参数、参数数量与类型严格匹配；拒绝具名/可选参数/闭包/函数值）、`return`（无值仅 Unit 返回）、序列/分组、`()`。
- 降级要点：`if` 用 then/else/merge 基本块与 PHI，死分支不参与 PHI；不带 else 直接 false→merge；`match` 单 catch-all 直降 body，无 catch-all Bool 直接比较首字面量 CondBr 到两 case，其余用 `match_test_` 链 + `match_case_` + `match_merge_` PHI；`Unit` 值用 null pointer，`ret void`；参数 `Unit` 映射 null pointer。
- 关键 MoonMIR 发现与规避：aarch64 后端独立 ICmp 转换（`cmp_eq/ne/lt/gt/ge/le`）用 64 位比较而忽略 i32 位宽，且 aarch64 C ABI 不保证 `int` 参数寄存器高 32 位符号扩展，导致负参数独立有符号比较错误（如 `compare(-5,2)`、`is_positive(-3)`、`compare(-1,-1)`）。`frontend/lower.mbt::comparison_operands` 对所有 Int 比较先 `createSExt` 到 i64 再 ICmp（两后端均支持 SExt(32,64)）规避；未修改 MoonMIR。
- ABI/符号：MoonMIR aarch64 输出函数符号带前导下划线（`_fib`、`_echo_unit`），riscv64 无前缀；C 驱动在 `__aarch64__` 下用 `extern ... __asm__("_name")` 别名，`unit_arg` 的 Unit 参数按 `void *` 传 `NULL`。

### 测试与端到端结果

- `moon test --target native -p wzzc-dev/frontend`：47/47，0 failed；文件分布 `parse_smoke_test` 1、`basic_test` 5、`ops_test` 6、`calls_test` 5、`control_test` 12、`assembly_test` 6、`negative_test` 12。
- `assembly_test.mbt` 同时断言 riscv64/aarch64：算术寄存器与 `.global`/符号前缀、fib 递归调用与 signed 分支比较、Int 比较的 `sext.w`/`lsl+asr` 符号扩展、Bool equality/not/and/or、Int/Bool match 的 `match_test_/match_case_/match_merge_`、Unit 参数/返回与调用符号。
- `negative_test.mbt` 覆盖 parser 报错、顶层声明/函数修饰、不支持类型/表达式/运算符/模式/变量与调用、操作数类型错误、返回/body/Never、if 条件与分支、match 空/Unit/重复/非完整/分支类型等；并记录 parser 语法边界：顶层自由表达式是 parse error (`1 + 2`)，`const X = 1` 归入 TopLetDef 报 `top-level let bindings are not supported...`，`let x = return 1` 是 parse error（改用 `let x = if true { return 1 } else { return 2 }` 构造 Never），`match return 1 {...}` 是 parse error，`+x` 被 parser 化为 `~+` 调用后提取器报 `unsupported unary operator '+' in the subset`，泛型源码写法为 `fn [T] id(x : T) -> T { x }`。
- 端到端：`frontend/verify_cross.sh` 生成 `frontend/asm/acceptance_{riscv64,aarch64}.s`，`riscv64-linux-gnu-gcc` / `aarch64-linux-gnu-gcc` 汇编并静态链接 `c/main.c`，`qemu-riscv64-static` / `qemu-aarch64-static` 运行；两架构输出均与 `frontend/c/expected.txt` 的 27 行手工计算一致（fib(10)=55、fib(12)=144、classify/bool_match/bool_same/arithmetic/negate/compare/different_only/is_positive/maybe_bump/unit_arg 等），脚本退出 0。
- workspace 级检查：`moon check --target native` 当前 0 errors（剩余 141 warnings 均来自既有 MoonLLVM/MoonMIR 依赖包；frontend 自身已清理 `Map::new()` deprecation 与 test_support 不可达 catch 警告）；`moon test --target native -p wzzc-dev/frontend` 退出 0。

### 已知限制与说明

- 未改 MoonLLVM/MoonMIR/either 代码；不写 MoonAs/MoonLD；不做 x86_64 后端；不发注册表包；未 commit/push。
- 逻辑 `&&`/`||` 降级为 eager `and`/`or`，无短路求值；`Int` i32 算术不做溢出检查，`/`、`%` 为有符号语义；`Unit` 参数 ABI 为 `ptr`（调用方传 `NULL`）。
- match 仅 Int/Bool + 字面量/wildcard/binding；不支持 guard/区间/或/构造器/记录/元组/数组/字符串模式；类型系统不含 String/Array/struct/enum/tuple/Option/闭包/泛型/effect/borrow/async/FFI/可变/循环/顶层常量/test/import。
- parser 语法边界影响可表达范围（见上）；`ast.mbt` 已支持 `Group` 递归提取。MoonMIR DCE 可能消除未使用的纯表达式（如 `echo_unit` 中 `let _ = x * 2` 的 add 被消除），测试断言按最终汇编调整。
- 文档：`frontend/README.md` 含子集定义、管线文件职责、覆盖表、ABI/已知限制与扩展指南。

### 后续建议

1. 实现 `&&`/`||` 短路（控制流 + PHI/select），保持子集类型不变，改动集中 `lower.mbt`。
2. 扩展循环（`while`/`for`）与可变局部（alloca/load/store 或 SSA PHI）。
3. 视需要支持一元 `+`（把 parser 的 `~+` 显式映射为 `SUn("+", ...)` 并在 typecheck/lower 支持）或保持明确拒绝。
4. 对象/聚合特性（元组/Option/struct/String/Array）需先设计内存布局与运行时 ABI，再增量落地。
5. 向上游 MoonMIR 报告 aarch64 独立 i32 ICmp 比较问题；上游修复后评估移除前端 i64 符号扩展规避。

## 阶段 5 frontend 扩展：短路、循环与可变局部（wzzc-dev/frontend）

### 新增子集

- `&&`/`||` 短路：`lower.mbt` 改为先求 LHS，`&&` 为假或 `||` 为真时跳过 RHS；生成 `rhs`/`merge` 基本块 + PHI，RHS 终止（`return`）时只剩短路常量参与合并。旧的 eager `and`/`or` 断言已更新。
- `while cond { body }`（结果 `Unit`）：`while_cond_`/`while_body_`/`while_merge_` 三块，body 回边到 cond；`while ... else`、label 拒绝（`else` 形式 parser 直接 parse error）。
- C 风格 `for i = init; cond; i = step { body }`（结果 `Unit`）：恰好一个 init、一个 step 且 step 更新同一变量，条件可省略；`for ... else`、label、`where`、多绑定拒绝；`for x in ...`（`ForEach`）因无 Array/Range 迭代源继续拒绝。降级为 `for_cond_`/`for_body_`/`for_step_`/`for_merge_` 四块，循环变量为 alloca。
- `let mut x = e` 与赋值：`Int`/`Bool`/`Unit`，类型由初值推断（注解仅校验）；`x = e` 严格类型匹配，只写 `let mut`/`for` 变量；`x +=/-=/*=/=/=%=` 只支持 `Int`；`let` 同名遮蔽外层 `let mut` 后不可赋值。降级用 alloca/store/load，读取一律 load（`mut_env` 覆盖 `env`）；`Unit` 绑定不分配 alloca。

### 发现与修复（均在 frontend 内）

- `for` step 曾把 step 表达式裸降级（无赋值），导致 `sum_range` 死循环；改为提取为 `SAssign` 后修复。`moon test` 全绿但 qemu 挂死暴露了它，说明 IR 结构断言不足以覆盖语义——`loops_test` 补了端到端风格的短路/循环用例，`verify_cross` 是最终判据。

### 测试与端到端结果

- `moon test --target native -p wzzc-dev/frontend`：56/56（新增 `loops_test` 8；`assembly_test` +1 while/for 汇编断言）。
- `frontend/verify_cross.sh`：riscv64 与 aarch64 两架构输出均与 `c/expected.txt` 的 40 行手工计算一致（原 27 行不回退；新增 `sum_to`、`sum_range`、`count_down`、`short_circuit_probe`、`recursive_rhs`，覆盖短路时 RHS 调用不执行与递归 RHS）。
- 未改 MoonLLVM/MoonMIR/either 代码；未 commit/push。

### 剩余限制

- `break`/`continue`/label、`for x in ...`、字段/下标赋值（`Mutate`/`ArraySet`）、一元 `+` 继续拒绝（见 `frontend/README.md` 已知限制）。

## 阶段 6 frontend 扩展：for-in 整数范围、break/continue 与 label、一元 +（wzzc-dev/frontend）

### 新增子集

- `for x in` 整数范围：`for i in lo..<hi`、`lo..=hi`、`lo..<hi`、`lo>=..hi`、`lo>..hi`（结果 `Unit`，恰好一个变量模式、空 init/continue_block、两端界须为 `Int`）。降级为 `for_each_cond_`/`for_each_body_`/`for_each_step_`/`for_each_merge_` 四块：界只求值一次，循环变量为 i32 alloca，含端点用 `<=`/`>=`，反向范围每次步进 `-1`，`continue` 跳 step 块。集合/数组迭代仍拒绝（需 Array 类型与堆分配，留待对象模型阶段）。
- `break`/`continue` 含 label：`break`、`continue`、`break label~`、`continue label~`（结果 `Never`）。typecheck 维护 `LoopCtx` 栈、lower 维护 `LoopTarget` 栈（`label`/`merge_bb`/`continue_bb`），无 label 跳最内层、有 label 跳匹配外层（内层同名遮蔽）；`break` 跳 merge，`continue` 跳条件块（C 风格 `for` 跳 step 块）。`break` 带值参数、`continue` 带参数、循环外跳、未知 label 均报错。`label~: { ... }` 普通块的 label 不可被引用。
- 一元 `+`：parser 内部 `~+` 调用由提取器显式映射为 `SUn("+", ...)`，typecheck 要求 `Int`、lower 恒等。

### 发现与修复（均在 frontend 内）

- 首次 `..=` 降级误按排他处理（`range_sum_inclusive(10)` 得 45 而非 55、`range_count(5)` 得 5 而非 6）；改为 `inclusive`/`reverse` 标志驱动 `SLT`/`SLE`/`SGT`/`SGE` 与步进 ±1 后双架构与手算一致。`for x in` 的 `continue` 跳 step 而非条件块（否则步进丢失）。

### 测试与端到端结果

- `moon test --target native`（workspace）：412/412；`moon check --target native` 0 errors。
- `frontend/verify_cross.sh`：riscv64 与 aarch64 两架构输出均与 `c/expected.txt` 的 53 行手工计算一致（原 40 行不回退；新增 `range_sum`、`range_sum_inclusive`、`range_count`、`range_down`、`range_down_exclusive`、`capped_sum`、`outer_break`、`outer_continue`、`unary_plus`）。
- 未改 MoonLLVM/MoonMIR/either 代码；未 commit/push。

### 剩余限制

- `for x in` 集合/数组迭代（需 Array 类型与堆分配）、`label~: { ... }` 普通块 `break label~`、字段/下标赋值（`Mutate`/`ArraySet`）继续拒绝（见 `frontend/README.md` 已知限制）。

## 阶段 7 frontend 扩展：对象模型与运行时接入（Array[Int] / String，wzzc-dev/frontend）

### 调研与设计（frontend/object-model-design.md）

- `gh api` tarball 拉 `moonbitlang/moonbit-native-runtime`（Apache-2.0）到 `/tmp/native-runtime-ref` 只读参考：对象头 `struct moonbit_object { int32_t rc; uint32_t meta; }`，rc 低 5 位为 kind（VAL_ARRAY=1）+ 循环回收状态，bits 5..31 为引用计数（`count << 5`）；`meta` 对数组即长度；`moonbit_malloc`/`moonbit_malloc_array`/`moonbit_incref`/`moonbit_decref` 与 trial deletion 循环回收。MiniMoonbit2025 的 `IntArray { length, capacity, data* }` 两缓冲模型无头无 rc，与真实 ABI 不兼容，故复用上游单头布局。
- 设计决定：`Array[Int]`/`String` 均用 8 字节头 + 连续 payload（String 为 UTF-16 码元）；分配器用系统 `malloc` + 简单头，首版只分配不回收（rc 正确初始化为 1，但不生成 incref/decref）；下标越界未定义；元素寻址用 `[0 x T]` 数组型 GEP、`length()` 读头 `meta`，规避 MoonMIR GEP 翻译限制。

### 新增子集

- 类型：`Array[Int]`、`String`（参数/返回值/`let`/`let mut` 均可，IR 中为 `ptr`）。
- `Array[Int]`：字面量 `[e0, ...]`（元素全 `Int`）、`a[i]` 读、`a[i] = v` 写、`a[i] += v` 等增量写、`xs.length()`、`for x in xs` 迭代（循环变量只读）。
- `String`：字面量（转义 `\n`/`\t`/`\r`/`\\`/`\"`/`\'`/`\0`/`\u{XXXX}` 解码为 UTF-16 码元）、`a + b` 拼接、`s.length()`。
- 运行时 `frontend/runtime/runtime.c`：`mb_array_make_raw`、`mb_string_make_raw`、`mb_string_concat`（aarch64 用 `__asm__("_mb_*")` 别名适配 MoonMIR 的 `_` 前缀）。

### 发现与规避（均在 frontend 内，未改 MoonMIR）

- MoonMIR 的 GEP 翻译只支持首下标 0/标量 Imm 与后续 ArrayType/StructType 下标：标量 pointee 的 `[0, idx]` 与 `[-1, 1]` 均报 `IRTranslateError`。规避：元素寻址改 `[0 x T]` 数组型 GEP，`length()` 改 `GEP i8, [-8]` 回头 + `struct { i32, i32 }` 字段 1。aarch64 外部声明符号同样带 `_` 前缀，运行时以 `__asm__` 别名声明。
- 旧负例（String/Array[Int] 拒绝、`for x in` 非范围拒绝）随子集扩张更新为新诊断断言。

### 测试与端到端结果

- `moon test --target native -p wzzc-dev/frontend`：75/75（新增 `objects_test` 4、`objects_negative_test` 4）；`moon check --target native` 0 errors。
- `frontend/verify_cross.sh`：riscv64 与 aarch64 两架构输出均与 `c/expected.txt` 的 63 行手工计算一致（原 53 行不回退；新增 `array_literal_sum`、`array_index_assign`、`array_length`、`array_for_in_sum`、`array_make_and_sum`、`string_length`、`string_concat_length`、`string_literal_length`）。
- 未改 MoonLLVM/MoonMIR/either 代码；未 commit/push。

### 剩余限制

- 只分配不回收（无 incref/decref、无 GC）；`Array[T]`（T 非 `Int`）、引用元素数组、切片、`String` 迭代/索引/比较、`match` 数组/字符串模式继续拒绝（见 `frontend/README.md` 已知限制与 `object-model-design.md` 2.5）。

## 阶段 8 frontend 扩展：引用计数回收与引用元素数组（wzzc-dev/frontend）

### 实现

- `frontend/runtime/runtime.c`：`mb_incref`/`mb_decref`（decref 到 0 释放；`REF_ARRAY` 递归 decref 每个 `void *` 元素再 `free`）、`mb_ref_array_make_raw`（`REF_ARRAY` 块）、`mb_live_count`（已分配未释放 headed 对象计数，供验收泄漏检查）。
- `frontend/lower.mbt`：所有权模型——`lower_expr` 返回的计数对象值一律新鲜所有权（变量读 incref：`let mut` load 后 incref、`env` 读也 incref）；消费方 decref，除非所有权转移（数组字面量元素、下标写、调用实参、`let`/`let mut` 绑定、`return`/`resume`、`for x in` 每轮元素）。`drop_scopes` 栈记录每层 `let`/`let mut` 计数绑定，正常结束逆序 drop，`return`/`break`/`continue` 经 `unwind_scopes` 释放；函数/闭包参数作用域在返回时 drop；闭包不可变引用捕获存入环境时 incref、返回时 decref。
- 类型放行：`Array[String]`、`Array[Array[...]]`（任意嵌套）全链路（ast/typecheck/lowering），函数类型元素仍拒绝。

### 发现与修复

- 双自由调试：`TEBin "+"` 与 `TELength`/`TEIndexGet`/`TEIndexSet`/`TEForEachArray` 在“`env` 读借用”假设下残留无条件 decref，与参数作用域 drop 重复；统一为“读一律 incref”模型后消除。C 驱动手工构造对象需按所有权转移每调用授予一个引用（同对象多次调用时计数相应上调）。

### 测试与端到端结果

- `moon test --target native`（workspace）：442/442（新增 `refcount_test` 6）；`moon check --target native` 0 errors。
- `frontend/verify_cross.sh`：riscv64 与 aarch64 两架构输出均与 `c/expected.txt` 的 91 行手工计算一致（原 81 行不回退；新增 `string_array_total_length`、`nested_array_sum`、`deep_array_sum`、`string_array_first_length`、`string_array_replace_first`、`string_concat_drop`、`make_string_array_drop`、`nested_drop`、`return_and_drop` 与泄漏检查 `mb_live_count()=0`）。
- 未改 MoonLLVM/MoonMIR/either 代码；未 commit/push。

### 剩余限制

- 树形引用计数：纯引用环泄漏，循环回收（trial deletion）未实现（见 `object-model-design.md` 2.2 TODO）；闭包 `return` 提前退出时捕获 decref 跳过（泄漏一个计数，无 UB）；`mb_alloc_raw` 裸内存（闭包环境/handler 帧）仍泄漏；函数类型元素、切片、`String` 迭代/索引/比较继续拒绝。

## 阶段 9 frontend 扩展：带值 break 与 nobreak（wzzc-dev/frontend）

### 查证

- parser 0.4.10：`Break(arg~ : Expr?, label~ : Label?, loc~)`——值与 label 是两个独立字段，`break label~ v` / `break v` / `break label~` 三种写法均可解析（grammar `POST_LABEL option(expr)`）。
- core 语义（官方编译器 probe 实测）：普通块结果统一块末值与全部 `break label~` 值（不统一报 4014，无值 break 计 `Unit`）；循环带值 `break` 必须有 `nobreak`（否则 4110/4108），`nobreak` 值与 `break` 值统一；`Never` 落体/`nobreak` 允许，类型由 break 侧决定；`Unit` 目标接受无值 break 与 `break ()`。

### 实现

- `ast.mbt`：`SBreak(SubExpr?, String?)` 提取 `arg`；四种循环提取 `nobreak`（`while_else`/`for_else`/`else_block`）并去掉旧的 `else` 拒绝。
- `typecheck.mbt`：`collect_break_types` 遍历已检查的 `TypedExpr` 收集目标全部 break 值类型（跳过同名遮蔽与闭包/handle 边界）；`unify_break_types` 与块末/`nobreak` 值统一（无 `nobreak` 时非 `Unit` break 拒绝）。`C` 风格 `for` 额外收集 step 内的 break。
- `lower.mbt`：`LoopTarget.break_vals` 共享数组记录每个 break 前驱的（块, 值）；`TEBreak` 先求值再 `unwind_scopes`/`unwind_handles`；带 `nobreak` 的循环 cond-false 边改入 `*_nobreak` 块，`join_break_merge` 在 merge 建 PHI；`for x in` 数组的可迭代对象在 merge 的 PHI 合并后释放一次（break 前驱不漏）。

### 测试与端到端结果

- `moon test --target native`（workspace）：703/703（基线 688，新增 `valued_break_test.mbt` 15 个用例，更新 `control2_negative_test.mbt` / `labelled_block_test.mbt` 两处陈旧负例）。
- `frontend/verify_cross.sh`：riscv64 与 aarch64 两架构输出均与 `c/expected.txt` 的 645 行手工计算一致（原 627 行不回退；新增 18 行：普通块多 break 点、块末值混合、String/Array 堆值、while/for/范围/数组 `nobreak`、String 循环值，末尾 `mb_live_count()=0`）。
- `moon fmt --check` 干净；`moon check --target native` 0 errors。
- 未改 MoonLLVM/MoonMIR/either 代码；未 commit/push。

## 阶段 10 frontend 扩展：跨包泛型 impl（impl 级量化，wzzc-dev/frontend）

### 查证与拒绝点

- parser 0.4.10 实际支持 `impl[T] Tr for Box[T]`（探针实测 `reports: 0`，`TopImpl.quantifiers=[T]`、`self_ty=Name(Box, tys=[T])`）；此前 README 称不支持 impl 级量化是误判。
- 拒绝点：`ast.mbt::extract_impl` 对非空 impl 级 `quantifiers` 与带类型实参的 self 类型直接报错；`typecheck.mbt` 无 impl 级量化表示（`SubImpl` 缺字段），注册用 `impl_self_name`（只认 `TyNamed`）、`SMethodCall` 只绑定方法级量化、impl 工作列表在函数工作列表排空后才跑。

### 实现

- `SubImpl` 增加 `impl_type_params` / `impl_constraints`；提取时 impl 级量化经 `extract_quantifiers`，self 类型带实参 → `TyNamedArgs`（实参须引用 impl 级参数）；无 impl 级量化而 self 带实参 → collapse 为实例名 `TyNamed(instance_key)`（具体实例 impl，如 `impl Greeter for Box[Int]`）。
- typecheck：注册时校验 `TyNamedArgs` 的基类型 arity 与每个 impl 级参数被 self 实参决定；调用点 `find_impl` 模板回退用 `decode_instance_args`（前缀匹配 + `parse_ty_key`，`testpkg__Box__Int` 可解，不走首 `__` 切分的 `decode_instance_key`）把接收者实例名绑定回 impl 级参数，与方法级量化统一后 `instantiate_impl` 并 collapse 为 `TyNamed` 实例；单态化名 `impl_<Trait>_<instance_key(Base, impl_values)>_<method>`（方法级实参追加 `__<M>`）；函数与 impl 工作列表合并为同一不动点循环；`type_has_trait_impl` 接受 `TyNamed` 绑定以支持 impl 级约束。
- 附带修复：`DotApply(Constr, ...)` 把 `@alias.Enum::Variant.method()` 误当 effect 提升（`unknown effect 'NoWrap'`），按 `extra_info` 区分 enum 变体方法调用与 effect 操作；`extract_call_args` 抽出位置实参提取。

### 测试与端到端结果

- `moon test --target native -p wzzc-dev/frontend`：511/511（新增 `generic_impl_test.mbt` 9 个用例：本地单态化、字段读取、impl+方法级组合、impl 级约束、未决定参数/裸 self 类型拒绝、导入泛型 impl 前缀单态化、主包 impl for 导入泛型类型、导入泛型 enum）。
- `frontend/verify_cross.sh`：riscv64 与 aarch64 两架构输出均与 `c/expected.txt` 的 901 行手工计算一致（原 898 行不回退；新增 `imported_box_rank_int(7)=42`、`imported_box_rank_string(x)=42`、`imported_box_describe_int(7)=43`）。
- 未改 MoonLLVM/MoonMIR/either 代码；未 commit/push。

## 许可证与文档卫生基线（2026-12-25 核查，#495）

- HEAD（实测 `git log -1`）：根仓库 `7bef0b1`（2026-12-25）；MoonMIR
  `d830cd2`（2026-12-24）；MoonLLVM `e354751`（2026-12-22）；either
  `3795d9d`；moonbit-native-runtime `4d24a89`；core
  `c08494f31adb8cffed2eea1ce6842c4568e29552`（`frontend/cold_cache/
  fetch_core.sh` 钉死，`MOON_CORE_OVERRIDE` 机制）。
- MoonLLVM 与 MoonMIR **不是未修改的上游**：实测 `git diff
  --shortstat upstream/master..HEAD`——MoonLLVM 88 文件
  (+1463/-597)，3 个提交，基线 `upstream/master` `c544958`
  （2026-10-29）；MoonMIR 29 文件 (+3469/-309)，11 个提交，基线
  `ca528b4`（2026-10-29），含新增 x86_64 后端（#430）。修改说明见
  各 submodule 的 `MODIFICATIONS.md`（Apache §4(b)）。either 在钉死
  提交 `3795d9d` 与 `upstream/master` 完全一致（0 个提交 ahead）。
- 上游 PR（2026-12-25 `gh pr list` 实测，全部 OPEN）：
  moonbitlang/MoonLLVM #3/#6/#7/#8/#14；moonbitlang/MoonMIR
  #3/#6/#7/#8；moonbit-community/either #3。
- 计数口径纠正：`frontend/README.md` 的 "882/882" 与 "913 行" 为
  历史快照，已过期。实测（2026-12-25）`frontend/*_test.mbt` 中
  `^test` 块共 1167 个、83 个测试文件；`frontend/c/expected.txt`
  实际 1096 行，`c/test_expected.txt` 4 行。历史记录中的 882/913
  等数字保留在各阶段条目中仅作当时记录，不代表当前状态。
- 许可证：根目录与 `frontend/` 新增 Apache-2.0 `LICENSE`（取自
  `MoonLLVM/LICENSE`，与 `MoonMIR/LICENSE`、`either/LICENSE`
  逐字节一致）；根与 `frontend/` 的 `NOTICE` 列出全部第三方组件。
  prettyprinter 许可证未核实（GitHub license 元数据为 null，
  `.mooncakes` 检出无 LICENSE 文件，仅 moon.mod 声明 Apache-2.0）；
  详见 `docs/licensing.md`。core 的 fdlibm/V8/Go NOTICE 原文见
  `licenses/core-NOTICE.txt`。无 `moon.lock` 机制（`moon lock`
  子命令不存在），钉死策略见 `docs/licensing.md`。

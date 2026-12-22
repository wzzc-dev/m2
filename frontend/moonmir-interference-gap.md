# MoonMIR 干涉图缺 def × live_out 边（潜在缺陷，未触发）

> 报告用途：起草给 MoonMIR 上游的 PR 说明。**本仓库未修改 `MoonMIR/`
> 子仓库**；frontend 侧已用纯 SSA 形态（支配块定义的栈头/帧指针）
> 移除 #345 的 alloca 规避并通过双架构实跑，证明当前 IR 形态下
> 后端行为正确（见下文“为何当前未触发”）。

## 问题

`MoonMIR/GraphColoring.mbt` 的 `Function::build_interference_graph`
只对每条指令的 `live_in` 成员两两加边：

```moonbit
for inst in self.inst_iter() {
  ...
  for op1 in inst.live_in {
    for op2 in inst.live_in {
      graph.add_edge(op1, op2)
    }
  }
}
```

标准干涉图构造还应为每条指令的每个 `def` 与 `live_out` 中每个
（除 `def` 本身外）成员加边。缺失这批边时，两个在定义指令之后
同时存活的值可能被着上同一物理寄存器；若它们之间没有 `call`
的 caller-saved 保存/恢复兜底，第二次定义会覆盖第一次的值，
导致静默错误结果。

## 修复方向

在 `build_interference_graph` 的每条指令处理中补：

```moonbit
for def in inst.defs {
  if !(def is (IRegister(_) | FRegister(_))) {
    continue
  }
  for live in inst.live_out {
    if live != def && (live is (IRegister(_) | FRegister(_))) {
      graph.add_edge(def, live)
    }
  }
}
```

并在 `GraphColoring_wbtest.mbt` 补一条白盒用例：构造 def 与
live_out 共存活、但不出现在同一 `live_in` 中的指令序列，断言
两者之间存在干涉边。

## 为何当前未触发（实证）

- `LiveAnalysis.mbt` 的 `Instruction::live_analysis` 在每条指令的
  `live_in` 中已包含“定义在前序指令且存活到当前指令”的值；
  同一条指令的 `live_in` 两两加边在多数情况下补上了这对边。
- `PostRA.store_load_caller_saved_registers` 在每个 `call` 前后
  为 `live_out ∪ live_in` 中的 caller-saved 寄存器做栈保存/恢复，
  覆盖了残余的跨调用存活（`ask_break` 的 riscv64/aarch64 汇编
  中，`saved_head`/`frame` 经 `sd`/`ld` 栈槽跨 `mb_alloc_raw`
  存活）。
- frontend 的 `handle` restore 路径（`lower.mbt` 的
  `lower_handle`/`restore_handle`）已去掉 #345 的 alloca 槽规避，
  直接以压帧块定义的 SSA `saved_head`/`frame` 跨块使用（压帧块
  支配所有 `handle_body`/提前退出块）；`verify_cross.sh`
  双架构 161 行实跑与手算一致，含多帧 `ask_two_clauses` 与
  五次 dispatch 后提前 `return` 的 `ask_multi_dispatch`。

## 影响范围

子仓库内 `MoonMIR` 的全部后端（riscv64/aarch64 共用
`build_interference_graph`）。无已知触发用例；按约束未改子仓库，
待上游修复后 frontend 无需任何调整。

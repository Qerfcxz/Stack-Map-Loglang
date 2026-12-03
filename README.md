# SML (Stack-Map-Loglang)

[English](#english) | [中文](#中文)

---

## English

An experimental formal semantic deduction engine and logical language (Loglang) prototype based on a 5-stack, 6-map concatenative state machine.

> [!NOTE]
> **Status: Experimental Prototype (v2.0 — Work in Progress)**
>
> Version 2.0 is a refactoring of the earlier v1.2 prototype, aiming to simplify the underlying state machine into a smaller set of core primitives and move higher-level patterns into macro templates. **The 2.0 implementation is still incomplete**: several features and parts of the broader linguistic pipeline remain unimplemented and are planned for future updates.

### Overview

Traditional formal semantics (such as Montague Grammar) generally relies on syntactic trees, type-driven function application, and quantifier raising, while classical logical languages (such as Lojban) tend to encode predicates with predetermined argument slots and structural terminators.

**SML (Stack-Map-Loglang)** is a personal experimental attempt to explore an alternative, tree-free operational model: representing semantic composition through a linear concatenative state machine. By treating lexical items largely as unary sets, reifying events, and incrementally accumulating relations, restrictions, and scopes across stacks and associative maps, SML tries to express predicate structures and scope relationships without explicit phrase-structure trees.

### Abstract Machine Model (v2.0)

```text
State = ⟨ IS, NS, QS, WS, OS, SM, IM, OM, QM, AM, EM ⟩
```

#### 1. The 5 Stacks (Right end is Top)

| Component | Identifier | Description |
| :--- | :--- | :--- |
| **Input Stack** | `IS` | Queue of incoming tokens and lists awaiting dispatch (top-level lists are unpacked step by step). |
| **Number Stack** | `NS` | Pre-populated infinite sequence of non-negative integers (`0, 1, 2, ...`) used as fresh entity/variable IDs. |
| **Quantifier Stack** | `QS` | Stack storing entity IDs or quantifier targets awaiting processing. |
| **Wait Stack** | `WS` | Staging area for deferred terms, continuations, or intermediate tokens. |
| **Output Stack** | `OS` | Primary working stack where `!`-triggered reduction rules are evaluated. |

#### 2. The 6 Associative Maps

| Map | Identifier | Role |
| :--- | :--- | :--- |
| **Sets** | `SM` | Maps entity IDs to base set / category labels. |
| **Restrictors** | `IM` | Accumulates restrictor-domain expressions. |
| **Scopes** | `OM` | Accumulates nuclear-scope expressions. |
| **Quantifiers** | `QM` | Stores quantifier bindings / types. |
| **Arities** | `AM` | Stores predicate arity / slot metadata. |
| **Environment** | `EM` | Stores variable bindings and coreference environment entries. |

#### 3. Currently Implemented Core Primitives (`src/Main.hs`)

Execution alternates between dispatching tokens from `IS` to `OS` (`start_rule`, unpacking lists one element at a time) and reducing `OS` whenever `!` reaches the top (`loop_rule`):

* **Splicing**: `SPLICE` (concatenates two symbols/strings or two lists).
* **Lambda Calculus & Equivalence**: `ABSTRACT` (builds `λa.A`), `APPLY` (capture-avoiding beta-reduction), and `ELIMINATE` (cancels α-equivalent pairs).
* **Map Operations**: `INSERT`, `DELETE`, and `LOOKUP` across `SM`, `IM`, `OM`, `QM`, `AM`, and `EM` (missing keys reduce to `?`).
* **Stack Operations**: `BACK` (push to a stack), `GET` (pop from a stack; empty stack reduces to `?`), and `PERMUTE` (apply an index tuple `(α1,...,αn)` to the top `n` elements of a stack).
* **Permutation Combinators**: `SWAP`, `LEFT`, `RIGHT`, `TOP`, and `BOTTOM` for transforming permutation tuples.
* **Fallback**: An unmatched `!` reduces to `?`.
* **Macro Expansion (Parse-Time)**: Supports parametric definitions (`name [args] := body`), parameter substitution (`@param`), list splicing (`#@param`, `#(...)`), and loading macro template files via `:load`.

### Building and Running

The prototype in `src/Main.hs` requires **GHC 9.2 or later** (for `DuplicateRecordFields` and `OverloadedRecordDot`) and the `containers` library.

```bash
# Run directly with runghc
runghc src/Main.hs

# Or compile and run
ghc -O2 src/Main.hs -o sml
./sml
```

Useful REPL commands:

* `:load <file>` — Load macro definitions from a file
* `:macros` — List currently loaded macros
* `:m` — Toggle `IM`/`OM` display mode between `Concat` and `Raw`
* `:s` — Print current machine state
* `:r` — Reset stacks and maps (preserves loaded macros and display mode)
* `:q` — Quit
* `// <expr>` — Run an expression with step-by-step trace output

### Repository Structure

```text
.
├── English/
│   ├── Examples.txt         # Example derivations and test notes
│   ├── MacroTemplate.txt    # Macro template definitions
│   ├── Others.txt           # Design background and linguistic notes
│   ├── RuleSet.txt          # Reduction rules and abstract machine specification
│   └── SurfaceSyntax.md     # Surface syntax and macro usage notes
├── 中文/
│   ├── 例句.txt              # 例句推导与测试记录
│   ├── 宏模板.txt            # 宏模板定义
│   ├── 其他.txt              # 设计背景与语言学随想
│   ├── 规则集.txt            # 规约规则与抽象机规范
│   └── 表层语法.md          # 表层语法与宏使用说明
├── src/
│   └── Main.hs              # Reference prototype implementation (Haskell)
└── README.md                # Bilingual documentation
```

### Authorship and AI Assistance Notice

* **System & Rule Design**: The theoretical ideas, abstract machine structure, reduction rules, macro framework, and overall architecture were conceived and designed independently by the author.
* **Documentation Notice**: Some descriptive documentation—including parts of the surface syntax notes, explanatory text, and this `README.md`—was drafted or organized with AI assistance. Because AI-written summaries may contain inaccuracies or lag behind ongoing refactoring, **please treat `src/Main.hs`, `RuleSet.txt` / `规则集.txt`, and `Examples.txt` / `例句.txt` as authoritative if any discrepancy arises**.

---

## 中文

基于“五栈六映射”（5-Stack 6-Map）串接式状态机的实验性形式语义推导引擎与逻辑语言（Loglang）原型。

> [!NOTE]
> **当前状态：实验性原型（v2.0 — 重构与完善中）**
>
> 2.0 版本是对此前 1.2 版本的重构尝试，主要目的是将底层状态机精简为一组更基础的规约原语，并将上层句法组合迁移到宏模板中实现。**目前 2.0 版本还不完善**，设计中的部分功能与完整推导流程尚待后续逐步实现和补充。

### 项目简介

传统形式语义学（如蒙太格语法）通常依赖句法树递归、类型驱动的应用与量词提升，而经典的人造逻辑语言（如 Lojban）一般需要为谓词预设固定数量的论元槽位，并借助终结符来消解结构歧义。

**SML (Stack-Map-Loglang)** 是一个个人探索性质的实验项目，尝试在不显式构建句法树的前提下，通过线性的串接式状态机来表达语义组合过程：将实词统一看作一元集合、将动作事件本体化，并在栈与映射表中逐步累积修饰关系、限制域与核域，从而刻画命题结构与辖域关系。

### 抽象机模型 (v2.0)

```text
State = ⟨ IS, NS, QS, WS, OS, SM, IM, OM, QM, AM, EM ⟩
```

#### 1. 五个栈结构（均以右端为栈顶）

| 组件名称 | 缩写标识 | 说明 |
| :--- | :--- | :--- |
| **输入栈** | `IS` | 存放待分发的 Token 与列表（栈顶为列表时会逐步拆包弹出）。 |
| **数字栈** | `NS` | 预置从 `0` 开始的无限递增非负整数序列（`0, 1, 2, ...`），用于分配新实体或变元标号。 |
| **量化栈** | `QS` | 存放等待量化处理的实体标号或目标。 |
| **等待栈** | `WS` | 暂存区，用于存放延迟求值的项、延续闭包或中间状态。 |
| **输出栈** | `OS` | 主工作栈，当 `!` 到达栈顶时触发对应规约规则。 |

#### 2. 六个关联映射表

| 映射表 | 缩写标识 | 用途说明 |
| :--- | :--- | :--- |
| **集合映射** | `SM` | 记录实体所属的基底集合或类别名称。 |
| **限制域映射** | `IM` | 累积限制域（Restrictor）相关表达式。 |
| **核域映射** | `OM` | 累积核域（Nuclear Scope）相关表达式。 |
| **量化映射** | `QM` | 记录实体对应的量化词绑定或类型。 |
| **元数映射** | `AM` | 记录谓词的元数（Arity）或格框相关元信息。 |
| **环境映射** | `EM` | 记录跨子句照应、变元绑定等环境信息。 |

#### 3. 当前已实现的核心原语（`src/Main.hs`）

引擎在“从 `IS` 分发 Token 至 `OS`（`start_rule`，遇列表逐项解包）”与“由栈顶 `!` 触发规约（`loop_rule`）”之间交替执行，目前已实现的底层原语包括：

* **拼接操作**：`SPLICE`（支持两个符号字符串或两个列表的拼接）。
* **λ-演算与等价消除**：`ABSTRACT`（构造 `λa.A`）、`APPLY`（带避捕重命名的 β-归约）、`ELIMINATE`（若两项 α-等价则相互抵消）。
* **映射表操作**：针对 `SM` / `IM` / `OM` / `QM` / `AM` / `EM` 的 `INSERT`、`DELETE`、`LOOKUP`（键不存在时回退为 `?`）。
* **栈操作**：`BACK`（压入指定栈）、`GET`（从指定栈弹出至 `OS`，栈空时回退为 `?`）、`PERMUTE`（对指定栈顶 `n` 个元素应用置换元组 `(α1,...,αn)`）。
* **置换元组变换**：`SWAP`、`LEFT`、`RIGHT`、`TOP`、`BOTTOM`。
* **兜底规则**：未匹配到任何规则的 `!` 归约为 `?`。
* **解析期宏展开**：支持带参数宏定义（`name [args] := body`）、参数替换（`@param`）、列表展开拼接（`#@param`、`#(...)`），以及通过 `:load` 从外部宏模板文件批量加载。

### 编译与运行

`src/Main.hs` 仅依赖 `base` 与 `containers`，由于使用了 `DuplicateRecordFields` 和 `OverloadedRecordDot` 扩展，需要 **GHC 9.2 及以上版本**。

```bash
# 直接通过 runghc 运行
runghc src/Main.hs

# 或编译为可执行文件后运行
ghc -O2 src/Main.hs -o sml
./sml
```

常用 REPL 指令：

* `:load <file>` —— 从文件加载宏定义
* `:macros` —— 查看当前已加载的宏列表
* `:m` —— 切换 `IM`/`OM` 的显示模式（`Concat` 拼接模式 / `Raw` 原始结构模式）
* `:s` —— 打印当前状态机状态
* `:r` —— 重置各栈与映射表（保留已加载的宏与显示模式）
* `:q` —— 退出程序
* `// <expr>` —— 开启单步追踪并执行表达式

### 仓库目录结构

```text
.
├── English/
│   ├── Examples.txt         # 例句与测试推导记录（英文版）
│   ├── MacroTemplate.txt    # 宏模板定义（英文版）
│   ├── Others.txt           # 设计背景与语言学随想（英文版）
│   ├── RuleSet.txt          # 规约规则与抽象机规范（英文版）
│   └── SurfaceSyntax.md     # 表层语法与宏使用说明（英文版）
├── 中文/
│   ├── 例句.txt              # 例句与测试推导记录
│   ├── 宏模板.txt            # 宏模板定义
│   ├── 其他.txt              # 设计背景与语言学随想
│   ├── 规则集.txt            # 规约规则与抽象机规范
│   └── 表层语法.md          # 表层语法与宏使用说明
├── src/
│   └── Main.hs              # 参考原型实现（Haskell）
└── README.md                # 双语项目说明文档
```

### 原创性与 AI 辅助说明

* **设计与架构**：本项目的整体构想、抽象机模型、规约规则体系以及宏机制的设计本身，均由作者本人独立完成。
* **文档编写说明**：项目中部分描述性文档（包括表层语法说明、部分文字阐述以及本 `README.md`）由 AI 协助整理和撰写。由于 AI 在归纳过程中可能存在理解偏差，或未能完全同步代码重构进度，**如描述性文档与实际行为存在不一致，请以 `src/Main.hs`、`规则集.txt` / `RuleSet.txt` 及 `例句.txt` / `Examples.txt` 为准**。

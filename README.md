# SML (Stack-Map-Loglang)

**[English](#english) | [中文](#chinese)**

---

<a id="english"></a>

## SML (English)

> An experimental concatenative formal semantics engine and logical language (Loglang) prototype based on a 5-stack, 6-map abstract machine and 19 core reduction rules.

> [!NOTE]
> **Status: Experimental Specification & Work in Progress (v2.1)**  
> Version 2.1 builds upon the v2.0 refactored microkernel by decoupling formula construction, named variable closure, and host merging alongside the existing one-step quantification macros. While the core microkernel and macro mechanisms have been validated against 12 test cases in `English/Examples.txt`, **this version is still incomplete**: common generalized quantifier expansions, negation mechanisms, `Ω` domain transformations, and adjectives/adverbs are not yet implemented and remain reserved for future updates.

### Overview

Traditional formal semantics (such as Montague Grammar) generally relies on compositional syntax trees and quantifier raising, while conventional logical conlangs (such as Lojban) often pre-assign rigid predicate argument places (`x₁, ..., xₙ`) and depend on structural terminators to resolve grouping ambiguities.

**SML (Stack-Map-Loglang) v2.1** explores a tree-free, left-to-right postfix concatenative state machine for semantic composition. Nouns and predicates are generated uniformly as base sets differentiated only by arity (`AM`), situations are reified as entities (`Ω`) with fixed-valence tuples, and declarative clauses, relative clauses, and clause coordination are handled either in one step via `InnerQuantMacro` and `OuterQuantMacro`, or incrementally via `QuantMacro`, `VarQuantMacro`, and `InnerMergeMacro` / `OuterMergeMacro` over a Quantifier Stack (`QS`) and an Output/Argument Stack (`OS`).

### Abstract Machine Model (v2.1)

```text
State = ⟨ IS, NS, QS, WS, OS, SM, AM, IM, OM, QM, EM ⟩
```

#### 1. The 5 Stacks (Right end is Top)

| Component | Identifier | Description |
| :--- | :--- | :--- |
| **Input Stack** | `IS` | Holds instruction sequences, code blocks, and unpacked lists to be popped from left to right. |
| **Number Stream** | `NS` | Pre-populated infinite stream of natural number strings (`"0"`, `"1"`, `"2"`, ...) used to allocate unique entity IDs. |
| **Quant Stack** | `QS` | Stores entity IDs awaiting quantifier closure, governing variable lifetimes and scope nesting order. |
| **Wait Stack** | `WS` | Temporary stack for higher-order continuation closures and pending modifiers dispatched by type tags. |
| **Output Stack** | `OS` | Immediate reduction workspace that serves as both the argument supply stack for predicates and the formula carrier during stepwise quantification. |

#### 2. The 6 Associative Maps (Keyed by Entity ID Strings)

| Map | Identifier | Function |
| :--- | :--- | :--- |
| **Set Map** | `SM` | Maps entity IDs to base set names or the situation domain (e.g., `"donkey"`, `"beat"`, `"Ω"`). |
| **Arity Map** | `AM` | Records entity valence/arity using Peano-style nested list depth (`0Macro` = `[]`, `1Macro` = `[[]]`, displayed as `0`, `1`, ...). |
| **Restrictor Map** | `IM` | Accumulates restrictor conditions and relative clause formulas inside `{β_i ∈ S_i \| IM[i]}`. |
| **Scope Map** | `OM` | Accumulates nuclear scope propositions. |
| **Quantifier Map** | `QM` | Stores quantifier kernels or writer macro pipelines (defaults to `"exist"` when `[]`). |
| **Environment Map** | `EM` | Bidirectional variable alias registry (`entity ID <-> variable name`) for cross-clausal anaphora and named quantification. |

### Main Features and Updates in v2.1

* **Minimal 19-Rule Microkernel**:  
  Simplified from earlier designs down to 5 stacks, 6 maps, 3 Start Rules, and 16 Loop Rules, removing specialized constructs such as `CM`, `PR`, focus register `<F>`, `Mmap`, `Fmap`, and `Map`.
* **Nominal-Predicative Parity & Fixed-Valence Tuples**:  
  Nouns and predicates share the same `SetMacro` generation mechanism, distinguished only by `AM`. During formula construction, `RelGenMacro` creates a situation entity `Ω` and consumes arguments from `OS` to assemble compact tuples (`<α_e, α_p, α_arg1, ...>`).
* **Unified One-Step Quantification & Decoupled Construction/Merging**:  
  * **One-step mode**: `InnerQuantMacro` and `OuterQuantMacro` unify declarative statements, relative clauses, event modification, and clausal connectives by permuting `QS`, folding quantified entities into the host's `IM` or `OM`, and retaining the host on `QS` and `OS`.
  * **Decoupled mode (v2.1)**: `QuantMacro` (including construction-only `(QuantMacro 0Macro ())`), `VarQuantMacro`, and `InnerMergeMacro` / `OuterMergeMacro` separate tuple construction, stepwise closure by variable name, and host merging to avoid high-arity permutation arithmetic in complex clauses.
* **Typed Dispatch on `WS`**:  
  Waiting macros interact with targets via type tags (`"SET_TYPE"`, `"WRITE_TYPE"`, `"PERMUTE_TYPE"`) through `BindMacro` and matching combinators.
* **Dynamic Permutation Macros**:  
  `SwapPermMacro`, `LeftPermMacro`, `RightPermMacro`, `TopPermMacro`, `BottomPermMacro`, and side-effecting variants (`SideTopPermMacro`, `SideBottomPermMacro`) adjust permutation tuples and counts dynamically via `"PERMUTE_TYPE"`.
* **Cross-Clausal Anaphora & Named Closure via `EM`**:  
  `PreVarMacro` (forward intercepting binding) and `PostVarMacro` (backward popping binding) move entities between `QS` and the bidirectional `EM` map, pairing with `VarCloseMacro` (returning entities to `QS`) or `VarQuantMacro` (closing formulas directly by variable name) to handle conditional and nested-relative donkey sentences.
* **Writer Macro Prototype**:  
  `QuantifierMacro`, `PropWriteMacro`, `SetWriteMacro`, `VarWriteMacro`, and `ClearWriteMacro` provide an initial low-level mechanism for rewriting quantifier expressions.

### Current Limitations (Pending Future Work)

Version 2.1 should be viewed as an interim kernel and macro-architecture prototype rather than a finished language system:

* **Generalized Quantifiers**: Only the symbolic placeholder `QuantifierMacro` and low-level `XXWriteMacro` prototypes exist; an intermediate library of common parameterized generalized quantifiers with explicit logical expansions is not yet implemented.
* **Negation**: Planned via `InnerNegMacro` / `OuterNegMacro` (or direct negation on `OS` in the decoupled pipeline) alongside generalized-quantifier-based local negation, but not yet added to the macro library.
* **Ω Domain Transformations**: Transforming `Ω` into modal or irrealis domains (such as possible worlds or dream worlds, with optional stacking) is outlined in `English/Others.txt` and remains to be implemented as concrete macros.
* **Adjectives and Adverbs**: Temporarily deferred until the generalized quantifier and negation models are settled.
* **Frontend Tooling & Natural-Language Realization**: Pass 1 preprocessing, compound word-formation templates, phonology, and orthography are still conceptual.

### Building & Running the Prototype

The reference interpreter is implemented in `src/Main.hs` (standard Haskell, using `containers` and `base`).

```bash
ghc -O2 src/Main.hs -o sml
./sml
```

Interactive REPL commands:
* `:load <file>` — Load macro definitions from a file (`<name> [args] := <body>` per line)
* `:macros` — List currently loaded macros
* `:m` — Toggle `IM`/`OM` display mode between `Concat` and `Raw`
* `:s` — Print current machine state
* `:r` — Reset all stacks and maps (preserves loaded macros and display mode)
* `// <expr>` — Execute an expression with step-by-step trace output
* `:q` — Quit

### Repository Structure

```text
.
├── English/
│   ├── Examples.txt         # 12 benchmark test cases and machine state outputs
│   ├── MacroTemplate.txt    # v2.1 macro source definitions and item-by-item notes
│   ├── Others.txt           # Design notes, current boundaries, and future plans
│   ├── RuleSet.txt          # Formal 19-rule specification (3 Start + 16 Loop rules)
│   └── SurfaceSyntax.md     # Surface syntax and macro behavior specification
├── 中文/
│   ├── 例句.txt              # 12 个测试例句输入、机器状态输出与说明
│   ├── 宏模板.txt            # 2.1 版宏定义源码与逐项功能说明
│   ├── 其他.txt              # 设计思路、当前边界与后续设想
│   ├── 规则集.txt            # 19 条核心规约规则与抽象机底层规范
│   └── 表层语法.md          # 表层语法与宏行为规范
├── src/
│   └── Main.hs              # Reference implementation (Haskell prototype)
└── README.md                # Project documentation (Bilingual)
```

### Authorship, AI Assistance & Translation Notice

* **System Design & Implementation**:  
  The SML formal model, the 5-stack 6-map abstract machine, the 19 reduction rules, the macro definitions, and the Haskell reference interpreter (`src/Main.hs`) were **designed and implemented entirely by the author**.
* **Documentation & AI Assistance**:  
  Some descriptive and explanatory documents (such as `表层语法.md` / `SurfaceSyntax.md` and narrative sections of the documentation) were drafted or organized with AI assistance based on the author's design and explanations.
* **English Translation Notice**:  
  In the `English/` directory, aside from the machine outputs (or program outputs regenerated by running the interpreter), **all English documentation was translated by AI**. If you encounter any unclear phrasing or discrepancies, please refer to the Chinese documents in `中文/` as the primary reference, and treat `规则集.txt`, `宏模板.txt`, `例句.txt`, and `src/Main.hs` as authoritative whenever descriptive text diverges from actual execution.

---

<a id="chinese"></a>

## SML (中文)

> 基于 5 栈 6 映射抽象机与 19 条核心规约规则的试验性串接式形式语义推导引擎与逻辑语言（Loglang）原型。

> [!NOTE]
> **当前状态：试验性规范与未完成原型 (v2.1)**  
> 2.1 版本在 2.0 重构微内核的基础上，补充了将“建式、按名量化与宿主合并”拆分开来的分步机制，并与原有的一步式量化宏并行兼容。目前微内核及基础宏机制已在 `中文/例句.txt` 的 12 个测试用例中跑通，但 **2.1 版本仍不完善**：常用的广义量词展开、否定机制、`Ω` 集合变换接口以及形容词/副词等部分尚未实装，有待后续逐步补全。

### 项目简介

传统形式语义学（如蒙太格语法）通常依赖句法树递归与量词提升，而常见的人造逻辑语（如 Lojban）往往采用固定位点谓词（`x₁, ..., xₙ`），需要依赖较多格位记忆与结构闭合词来消歧。

**SML (Stack-Map-Loglang) v2.1** 尝试用一种不构建显式语法树、按从左到右后缀顺序求值的串接式状态机来做语义组合。名词与谓词统一通过集合宏生成，仅以元数映射（`AM`）区分配价；每次构造命题时生成一个事态实体（`Ω`）并拼装固定配价元组；陈述句、定语从句以及复句连接既可以通过作用于量化栈（`QS`）和输出/论元栈（`OS`）的 `内量化宏` 与 `外量化宏` 一步完成，也可以通过 `量化宏`、`变量量化宏` 与 `内/外合并宏` 分步调度。

### 抽象机模型 (v2.1)

```text
State = ⟨ IS, NS, QS, WS, OS, SM, AM, IM, OM, QM, EM ⟩
```

#### 1. 五个栈（均以右端为栈顶）

| 组件名称 | 标识 | 说明 |
| :--- | :--- | :--- |
| **输入栈** | `IS` | 存放待执行的指令序列、代码块及展开后的列表流，按从左到右顺序出栈。 |
| **数字流** | `NS` | 预置无限递增自然数字符串流（`"0"`, `"1"`, `"2"`, ...），用于分配唯一实体标号。 |
| **量化栈** | `QS` | 存放尚未完成量词闭合的实体标号，决定变量的闭合时机与作用域嵌套顺序。 |
| **等待栈** | `WS` | 暂存高阶延续闭包与待触发修饰算子，通过类型标签进行匹配分发。 |
| **输出栈** | `OS` | 即时运算与规约工作台，兼作谓词的论元供给栈与分步量化过程中的公式承载栈。 |

#### 2. 六个映射（以实体标号字符串为键）

| 映射表 | 标识 | 用途 |
| :--- | :--- | :--- |
| **集合映射** | `SM` | 记录实体所属的基底集合名或事态集合（如 `"驴"`, `"打"`, `"Ω"`）。 |
| **元数映射** | `AM` | 以 Peano 嵌套列表的深度编码实体的配价元数（`0宏`=`[]`，`1宏`=`[[]]`，状态输出时展示为 `0`, `1`, ...）。 |
| **限制域映射** | `IM` | 累积实体的限制域修饰与定语从句条件（`{β_i ∈ S_i \| IM[i]}`）。 |
| **核域映射** | `OM` | 累积外模式下的核域命题。 |
| **量化映射** | `QM` | 记录实体的量词内核或编写宏管线；为空 `[]` 时按默认 `"exist"` 处理。 |
| **环境映射** | `EM` | 双向变量别名映射（`实体标号 <-> 变量名`），用于跨子句回指与按名量化。 |

### 2.1 版本的主要特性与更新

* **精简后的 19 条微内核规则**：  
  由早期的复杂版本精简为 5 栈 6 映射与 19 条核心规则（3 条起始规则 + 16 条循环规则），移除了 `CM`、`PR`、焦点寄存器 `<F>` 以及 `Mmap`、`Fmap`、`Map`。
* **名谓平权与固定配价元组**：  
  名词和谓词统一通过 `集合宏` 生成，仅通过 `AM` 区分元数。构式时由 `关系生成宏` 生成事态实体 `Ω`，并从 `OS` 消费对应论元拼接成紧凑元组（`<α_e, α_p, α_arg1, ...>`）。
* **一步式量化与分步建式/合并并行**：  
  * **一步式模式**：`内量化宏` 和 `外量化宏` 通过重排 `QS` 并将折叠结果写入宿主的 `IM` 或 `OM` 来统一处理陈述句、定语从句、事件修饰与复句连接，宿主保留在 `QS` 与 `OS` 上以便继续组合。
  * **分步模式（2.1 新增）**：引入 `量化宏`（含仅建关系元组的 `(量化宏 0宏 ())`）、`变量量化宏` 与 `内/外合并宏`，将建式、按变量名逐个量化与宿主合并拆分开，避免复杂长句中的高元排列心算。
* **`WS` 类型化等待链**：  
  等待算子驻留 `WS`，通过 `结合宏` 与匹配宏按 `"SET_TYPE"`、`"WRITE_TYPE"`、`"PERMUTE_TYPE"` 标签分发消费。
* **动态排列流水线**：  
  `交换排列宏`、`左/右/顶/底排列宏` 及带副作用版本（`副作用顶排列宏`、`副作用底排列宏`）可在 `"PERMUTE_TYPE"` 阶段动态改写量化类宏的排列与计数参数。
* **基于 `EM` 的跨句回指与按名量化**：  
  通过 `前变量宏`（前向拦截绑定）、`后变量宏`（后向弹出绑定）与 `变量闭合宏`、`变量量化宏` 配合，支持条件驴子句、嵌套定语驴子句以及按变量名直接从内到外闭合。
* **广义量词编写宏雏形**：  
  包含 `量词宏`、`性质编写宏`、`集合编写宏`、`变量编写宏` 与 `清空编写宏`，用于验证自定义量化重写管线。

### 当前局限与待实现内容

目前的 2.1 版本仍属于阶段性的内核原型，还有一些核心功能尚待后续完善：

* **常用广义量词**：目前仅有纯符号占位的 `量词宏` 和偏底层的 `XX编写宏` 雏形，能够暴露内部逻辑细节、可带参数的常用广义量词宏尚未实现。
* **否定机制**：已初步明确按 `内/外否定宏`（以及在分步管线中对 `OS` 公式直接取反）加广义量词局部否定的两层思路，但尚未正式写入宏库。
* **Ω 集合变换**：将默认 `Ω` 映射为“可能世界Ω”、“梦中世界Ω”并支持逐层叠加变换的构想已记录在 `中文/其他.txt` 中，具体宏接口尚待补齐。
* **形容词与副词**：在量化展开和否定方案稳定之前，形容词和副词的具体实现暂时搁置。
* **前端工程与自然语言化**：Pass 1 预处理工具链、构词复合模板以及音系/文字设计目前仍停留在初步构想阶段。

### 编译与运行

参考解释器实现位于 `src/Main.hs`（标准 Haskell 代码，仅依赖 `base` 与 `containers`）。

```bash
ghc -O2 src/Main.hs -o sml
./sml
```

REPL 常用指令：
* `:load <file>` — 从文件加载宏定义（每行格式为 `<宏名> [参数...] := <宏体>`）
* `:macros` — 查看当前已加载的宏
* `:m` — 切换 `IM`/`OM` 展示模式（`Concat` 字符串拼接 / `Raw` 原始嵌套列表）
* `:s` — 查看当前机器状态
* `:r` — 重置所有栈与映射（保留已加载的宏和展示模式）
* `// <expr>` — 单步追踪执行过程
* `:q` — 退出程序

### 目录结构

```text
.
├── English/
│   ├── Examples.txt         # 12 个测试例句输入与机器状态输出（英文版）
│   ├── MacroTemplate.txt    # 2.1 版宏定义源码与功能说明（英文版）
│   ├── Others.txt           # 设计说明、当前边界与后续设想（英文版）
│   ├── RuleSet.txt          # 19 条形式规约规则与底层规范（英文版）
│   └── SurfaceSyntax.md     # 表层语法与宏行为规范（英文版）
├── 中文/
│   ├── 例句.txt              # 12 个测试例句输入、机器状态输出与说明
│   ├── 宏模板.txt            # 2.1 版宏定义源码与逐项功能说明
│   ├── 其他.txt              # 设计思路、当前边界与后续设想
│   ├── 规则集.txt            # 19 条核心规约规则与抽象机底层规范
│   └── 表层语法.md          # 表层语法与宏行为规范
├── src/
│   └── Main.hs              # 参考实现（Haskell 原型）
└── README.md                # 项目主文档（中英双语）
```

### 关于原创性、AI 辅助与翻译说明

* **设计与实现**：  
  SML 的整体架构、抽象机模型、19 条规约规则、宏库设计以及解释器源码（`src/Main.hs`）**均由我本人独立构思并实现**。
* **文档编写说明**：  
  部分描述性文档（如 `表层语法.md` 等说明性文本的整理与撰写）是在我本人说明设计细节的基础上由 AI 协助编写完成的。
* **英文文档说明**：  
  `English/` 目录下的英文文档中，除了程序输出部分（由解释器运行得到或保留原始输出）外，**其余文本均由 AI 翻译**。若英文表述存在不够准确或引起歧义之处，请以 `中文/` 目录下的中文文档为准；若描述性文字与实际运行行为存在出入，请以 `规则集.txt`、`宏模板.txt`、`例句.txt` 及 `src/Main.hs` 的实际行为为准。

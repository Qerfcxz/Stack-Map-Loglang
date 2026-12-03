# SML 2.0 Surface Syntax and Macro Behavioral Specification

> **Notes and Notational Conventions**:  
> 1. **Evaluation Direction**: SML 2.0 adopts a left-to-right postfix state machine (constituents written earlier enter the stack first; operators are written to the right of the constituents they operate on).  
> 2. **Lexical Unit Convention**: In the current prototype input, parenthesized macro forms with arguments such as `(OuterQuantMacro 4Macro (1,2,3,4))` appear on the surface like multiple words, but in the concrete constructed language to be realized in the future, this **corresponds to a single independent word**; splitting them into parameterized forms at present is mainly for convenience of microkernel parsing and macro testing.  
> 3. **String and Symbol Conventions**: Practices in the code such as `"SET_TYPE"`, `"WRITE_TYPE"`, `"PERMUTE_TYPE"`, `"α0"`, `"β0"`, `"γ0"`, counting via nested lists `0Macro`–`9Macro`, and splicing logical formulas into strings are merely conventions adopted by the current interpreter for convenient parsing and output display, rather than the surface morphology of the future constructed language.  
> 4. **Scope of Version 2.0**: This document only describes lexical generation, unified quantification, permutation scheduling, cross-clausal variable anaphora, and the writer macro prototype already implemented in version 2.0. **Common generalized quantifier macros, negation mechanisms, and the implementation of adjectives/adverbs are not yet finalized or are temporarily deferred in the current version**, and are not prematurely elaborated here.

---

## Table of Contents
1. [Core Components and Dual-Stack Division (OS and QS)](#1-core-components-and-dual-stack-division-os-and-qs)
2. [Nominal-Predicative Parity and the WS Typed Wait Chain](#2-nominal-predicative-parity-and-the-ws-typed-wait-chain)
3. [Unified Quantification Mechanism: Statements, Relative Clauses, and Compound Sentences](#3-unified-quantification-mechanism-statements-relative-clauses-and-compound-sentences)
4. [QS Dynamic Permutation Pipeline (Permutation Macros)](#4-qs-dynamic-permutation-pipeline-permutation-macros)
5. [Cross-Clausal Anaphora and Variable Lifecycle (EM Map)](#5-cross-clausal-anaphora-and-variable-lifecycle-em-map)
6. [QuantMacro and XXWriteMacros (2.0 Prototype)](#6-quantmacro-and-xxwritemacros-20-prototype)

---

## 1. Core Components and Dual-Stack Division (OS and QS)

At the macroscopic level, SML 2.0 is driven by **1 number-stream stack (`NS`), 4 working stacks (`IS`, `QS`, `WS`, `OS`), and 6 attribute maps**:

```text
                    ┌────────────────────────────────┐
                    │   NS (Natural Number ID Stream) │
                    └───────────────┬────────────────┘
                                    │ Allocates fresh entity ID x
                                    ▼
 ┌──────────────────────────┐   ┌──────────────────────────┐   ┌──────────────────────────┐
 │  QS (Quantifier Scope)   │   │   WS (Typed Wait Stack)  │   │  OS (Argument / Work)    │
 │ Manages closure timing   │   │ Holds quant/var/perm ops │   │ Supplies predicate slots │
 └────────────┬─────────────┘   └────────────┬─────────────┘   └────────────┬─────────────┘
              │                              │ (Consumed by type-tag match) │
              │                              ▼                              │
              │          ┌────────────────────────────────────────┐         │
              └─────────►│  Inner / OuterQuantMacro (Unified Red.)│◄────────┘
                         └───────────────────┬────────────────────┘
                                             │ Writes to IM[host] or OM[host]
                                             ▼
                                  ┌───────────────────────┐
                                  │ Host kept on QS & OS  │
                                  └───────────────────────┘
```

* **Stack Responsibilities**:
  * **`IS` (Input Stack)**: Pops instructions and macro-expansion results sequentially from left to right.
  * **`NS` (Number Stream)**: Provides incrementing strings `"0"`, `"1"`, `"2"`, ... as unique entity IDs.
  * **`QS` (Quant Stack)**: Holds entity IDs that **have not yet undergone quantifier closure**, determining when variables are folded/destroyed and the nesting order of scopes.
  * **`WS` (Wait Stack)**: Holds modifier operators waiting to be triggered by subsequent entities or quantification operations (LIFO).
  * **`OS` (Output/Work Stack)**: Doubles as the immediate computation stack and **active argument supply stack**, providing constituents needed by subsequent predicates to build situation tuples.
* **Core Insight—Division of Labor between `QS` and `OS`**:
  `OS` handles **thematic position binding** (which predicate consumes an entity as an argument and which predicate slot it fills), whereas `QS` handles **quantificational scope and lifecycle** (when an entity is closed into which host's restrictor or nuclear scope). After being consumed from `OS`, an entity may still remain on `QS` awaiting outer quantification; or it may temporarily leave `QS` via `VarMacro` while staying on or re-entering `OS` multiple times.
* **6 Entity Attribute Maps** (keyed by entity ID strings):
  * `SM` (base set name, e.g., `"donkey"`, `"beat"`, `"Ω"`);
  * `IM` (restrictor expression, holding inner-mode modifiers / relative clause conditions);
  * `OM` (nuclear scope expression, holding outer-mode declarative propositions);
  * `QM` (quantifier writer pipeline; defaults to `"exist"` when empty);
  * `AM` (arity/valence; `0Macro` denotes an individual noun or 0-ary base set, while `1Macro`/`2Macro`... denote predicates of corresponding arity);
  * `EM` (bidirectional environment map, `entity ID ↔ variable alias`, for cross-clausal anaphora).

---

## 2. Nominal-Predicative Parity and the WS Typed Wait Chain

### 2.1 SetMacro (Unified Generation of Nouns and Predicates)
* **Syntax**: `(SetMacro count setName)` (e.g., `(SetMacro 0Macro donkey)`, `(SetMacro 2Macro beat)`).
* **Macro Behavior**:
  1. Pops a new entity ID `x` from `NS`;
  2. Initializes attributes: `SM[x] ← setName`, `AM[x] ← count`, `IM[x] ← []`, `OM[x] ← []`, `QM[x] ← []`;
  3. Pushes `x` **onto the top of both `QS` and `OS`**;
  4. Pushes type tag `"SET_TYPE"` onto `OS`, triggering the `WS` binding chain. Once pending matches on `WS` are handled (or if `WS` is empty), the tag is discarded, leaving `x` on `OS`.

### 2.2 Typed Dispatch Mechanism on WS
All waiting macros (`QuantMacro`, `XXWriteMacro`, initial `VarMacro` declaration, `VarCloseMacro`, and all `PermMacros`) park at the top of `WS` upon execution. When a subsequent action triggers the binding chain (`#BindMacro`) with a specific tag, the system inspects `WS` from top to bottom:

| Tag Type | Trigger Source | Matchable WS Operators | Post-Match Behavior |
| :--- | :--- | :--- | :--- |
| **`SET_TYPE`** | `SetMacro`, `VarMacro` (2nd ref) | `QuantMacro`, `XXWriteMacro`, `VarMacro` (1st), `VarCloseMacro` | Consumes the operator; depending on operator type, continues passing `SET_TYPE` / `WRITE_TYPE` down or stops propagation |
| **`WRITE_TYPE`** | Converted & passed by `Prop/Set/VarWriteMacro` | `QuantMacro`, `XXWriteMacro`, `VarMacro` (1st), `VarCloseMacro` | Same as above (`QuantMacro` takes the `WriteSpliceMacro` branch under this tag) |
| **`PERMUTE_TYPE`** | `InnerQuantMacro`, `OuterQuantMacro` | All `PermMacros` | Consumes the permutation macro, rewrites the permutation tuple (and optionally the count), and continues passing `PERMUTE_TYPE` down |

* **Stop-on-Mismatch and Anti-Overconsumption**: As soon as a type-mismatched operator is encountered (e.g., `"PERMUTE_TYPE"` encountering a `QuantMacro` beneath it), the binding chain terminates immediately and discards the current tag; unmatched operators remain intact on `WS` waiting for their rightful trigger.
* **Word Order Direction**: Because evaluation runs left-to-right and `WS` is a LIFO stack, waiting macros must be written to the **left** of their target action; if multiple operators of the same type act on the same target, the operator **closest to the target (rightmost)** executes first.

---

## 3. Unified Quantification Mechanism: Statements, Relative Clauses, and Compound Sentences

Version 2.0 no longer distinguishes separate declarative verb frames, clause-penetration macros, and connective macros; instead, it unifies them into two operators: **`InnerQuantMacro count perm`** and **`OuterQuantMacro count perm`**. The sole difference between them is whether the resulting quantified proposition is written into the host entity's **`IM` (restrictor)** or **`OM` (nuclear scope)**.

### 3.1 Full Execution Steps
When `(InnerQuantMacro count perm)` or `(OuterQuantMacro count perm)` is executed, the system performs four steps in order:

1. **Permutation Adjustment and Count Unpacking**:
   Decrements `count` by 1 (as the number of variables to be folded next), and pushes `perm` along with `"PERMUTE_TYPE"` onto `OS` to trigger `WS`, executing all permutation macros at the top of `WS` (see Section 4).
2. **Constructing the Situation and Fixed-Valence Tuple (`RelGenMacro`)**:
   * Pops the top predicate entity `p` from `OS` and reads its arity `k = AM[p]`;
   * Automatically generates a fresh situation entity `e` (equivalent to executing `(SetMacro 0Macro Ω)`): `e` enters the top of `QS` and triggers `WS` with `"SET_TYPE"` (thus a `QuantMacro` placed immediately to the left of the quantification macro and its permutation macros binds directly to this new situation `e`);
   * Continues popping `k` argument entities from `OS`, splicing them sequentially into a fixed-valence tuple:
     ```text
     <αe, αp, α_arg1, ..., α_argk>
     ```
     *Note: Due to stack LIFO behavior, arguments generated later (closer to the predicate's left) are popped first and placed earlier in the tuple, while arguments written earlier appear toward the end of the tuple (e.g., `Obj Subj Pred` produces `<α3, α2, α1, α0>`).*
3. **Reordering `QS` and Locking the Host**:
   Reorders the top `n` entities of `QS` using the finalized `perm` (position `1` corresponds to the top of `QS`), then pops the new top element (the entity at position `1` after reordering) as **host `D`**.
4. **Cascaded Quantifier Closure and Deferred Retention**:
   Continuously pops `count - 1` entities from `QS` (positions `2` through `count` after reordering). For each popped entity `x`:
   * If `IM[x]` is non-empty, wraps the set form as `{βx ∈ SM[x] | IM[x]}` and substitutes open variable `αx` in `IM[x]` with inner variable `βx`; if `IM[x]` is empty, simply writes `SM[x]`;
   * If `QM[x]` is empty, fallback logic wraps it with the existential quantifier as `exist(γx, set, currentScope)`; if `QM[x]` is non-empty, expands it according to the quantifier/writer pipeline stored in `QM[x]`; in both cases, open variable `αx` in the current scope is replaced by the corresponding outer variable (default `γx`);
   * Deletes all map entries for entity `x`. Because each pop wraps one outer quantifier layer around the inside, **position `2` after reordering lies at the innermost layer, and position `count` lies at the outermost layer**.
   * Once all folds finish, conjoins the final expression with `IM[D]` (for `InnerQuantMacro`) or `OM[D]` (for `OuterQuantMacro`) and writes it back to host `D`; finally pushes **`D` back onto the top of both `QS` and `OS`**, achieving deferred closure at sentence or clause boundaries.

### 3.2 Unified Expression of Three Syntactic Constructions
* **Ordinary Declarative Sentences**: Uses `OuterQuantMacro` so that the newly generated situation `Ω` sits at position `1` after reordering (e.g., `(1,2,3,4)`), writing the proposition into `OM[Ω]`.
* **Relative Clauses and Nominal Modification**: Uses `InnerQuantMacro`, bringing the modified target nominal entity to position `1` as the host via `perm` (e.g., `(4,1,2,3)`). The entire clause folds into that noun's `IM`; later, when the matrix clause closes that noun, its `IM` automatically forms a restricted set `{β ∈ S | clause condition}`.
* **Event Modification and Compound Clause Coordination**: Because host situation `Ω` remains at the top of `QS` and `OS` upon clause completion, multiple clausal situations can subsequently be passed directly as ordinary arguments to connective predicates (e.g., `imply` typed as `2Macro`), or `InnerQuantMacro` can bring an existing main situation to position `1` to attach event modifiers (e.g., attaching extra relations onto the main situation's `IM`).

---

## 4. QS Dynamic Permutation Pipeline (Permutation Macros)

Permutation macros reside on `WS` and dynamically rewrite the `perm` and `count` arguments of the immediately following quantification macro by matching `"PERMUTE_TYPE"`:

| Macro Name | Transformation on `perm` `(α1, α2, ..., αn)` | Effect on `count` |
| :--- | :--- | :--- |
| **`SwapPermMacro`** | Swaps first and last: `(αn, α2, ..., α1)` | Unchanged |
| **`LeftPermMacro`** | Cyclic left shift: `(α2, ..., αn, α1)` | Unchanged |
| **`RightPermMacro`** | Cyclic right shift: `(αn, α1, α2, ...)` | Unchanged |
| **`TopPermMacro`** | Appends new stack-bottom slot: `(α1, ..., αn, 1+n)` | Unchanged |
| **`BottomPermMacro`** | Prepends `1` and increments all by 1: `(1, 1+α1, ..., 1+αn)` | Unchanged |
| **`SideEffectTopPermMacro`** | Same as `TopPermMacro` | **`count + 1`** |
| **`SideEffectBottomPermMacro`** | Same as `BottomPermMacro` | **`count + 1`** |

* **Typical Use**: When a clause or modifier needs to bring in an extra associated entity at the top or bottom of a fixed syntactic frame, there is no need to rewrite the inner permutation tuple; one simply shifts positions and increments the count externally via permutation macros (see Example 6 in `examples.txt` / `例句.txt`).
* **Note**: The `count` passed out by a quantification macro represents **the number of entities on `QS` participating in this operation** (`1` host + `count - 1` closed entities), which does not have to equal the number of arguments consumed by the predicate on `OS` (`1` predicate + `AM[predicate]` arguments). When unclosed variables or externally restored variables are present, the two counts may differ.

---

## 5. Cross-Clausal Anaphora and Variable Lifecycle (EM Map)

For entities that must be shared across multiple clauses (such as covariant pronouns in donkey sentences), SML 2.0 does not rely on a complex global focus register; instead, it uses **`VarMacro varName`** and **`VarCloseMacro`** together with the bidirectional environment map `EM` to manually control when a variable leaves and returns to `QS`:

1. **Initial Declaration (Binding and Temporary Departure from `QS`)**:
   When `varName` is not yet registered in `EM`, `(VarMacro varName)` first enters `WS`. When the immediately following `(SetMacro ...)` creates a new entity `x`, `VarMacro` intercepts `"SET_TYPE"`/`"WRITE_TYPE"`, **pops `x` from the top of `QS`** (preventing premature closure and destruction in subsequent local quantifications), records the bidirectional entry `x ↔ varName` in `EM`, and continues propagating the original type tag upward. Meanwhile, `x` remains on `OS` and can participate normally in predicate construction for the current clause.
2. **Cross-Clausal Reference (Reading `EM` onto `OS`)**:
   When `varName` already exists in `EM`, writing `(VarMacro varName)` again directly queries `EM` to retrieve `x`, pushes `x` and `"SET_TYPE"` onto `OS`, and triggers `#BindMacro`. When `WS` is empty, this amounts to pushing a reference to entity `x` onto `OS` so a new predicate in the current clause can bind it again.
3. **Variable Closure (Returning to `QS` and Clearing `EM`)**:
   When the variable needs to be handed over to an outer quantification macro for unified closure, one writes a sequence of the form `VarCloseMacro [optional QuantMacro] (VarMacro varName)`:
   * The second-reference `(VarMacro varName)` pushes out `x` and `"SET_TYPE"`;
   * If `(QuantMacro ...)` sits immediately to its left, it first writes `QM[x]` for `x` and continues passing `"SET_TYPE"`;
   * It then reaches `VarCloseMacro`: `VarCloseMacro` moves `x` from `OS` back onto the top of `QS`, deletes the bidirectional entry from `EM`, and stops propagation (**without leaving an extra duplicate `x` on `OS`**). Thereafter, `x` can be folded along with `QS` by an outer quantification macro.

---

## 6. QuantMacro and XXWriteMacros (2.0 Prototype)

### 6.1 QuantMacro
* **Syntax**: `(QuantMacro quantName)`.
* **Behavior**:
  * When matching `"SET_TYPE"`: stores `QuantKernelMacro` in `QM[x]`, indicating that final expansion directly wraps the standard restricted form using that quantifier name: `quantName(γx, set, scope)`, and continues passing `"SET_TYPE"` upward.
  * When matching `"WRITE_TYPE"`: appends `QuantWriteKernelMacro` to the end of the `QM[x]` pipeline via `WriteSpliceMacro`, using the custom-written results as arguments to generate `quantName(var, set, scope)`, and continues passing `"WRITE_TYPE"` upward.

### 6.2 XXWriteMacros (Prototype Stage)
The 2.0 macro library includes four low-level writer macros, currently serving only as an experimental prototype for custom quantifier expansion:
* **`PropWriteMacro var`**: Replaces open variable `αx` with the specified string in the nuclear scope expression and pushes the modified scope to the bottom of the pipeline; converts the tag to `"WRITE_TYPE"`.
* **`SetWriteMacro`**: Pushes the base set name to the bottom of the pipeline; converts the tag to `"WRITE_TYPE"`.
* **`VarWriteMacro var`**: Pushes the specified variable name to the bottom of the pipeline; converts the tag to `"WRITE_TYPE"`.
* **`ClearWriteMacro`**: Resets `QM[x]` to `[]` and restores the type tag back to `"SET_TYPE"`, used to isolate or clear residual writer state from outer layers.

*(Note: As stated in `other.txt` / `其他.txt`, common generalized quantifier macros, internal logical expansion of parameterized quantifiers, and negation and adjective/adverb systems are not yet formally implemented in version 2.0; at present, `XXWriteMacros` only validate the feasibility of the underlying rewrite pipeline.)*
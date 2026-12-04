# SML 2.1 Surface Syntax & Macro Behavior Specification

> **Notes & Conventions**:  
> 1. **Evaluation Direction**: SML 2.1 uses a left-to-right postfix state machine (earlier tokens are pushed first; operators appear to the right of the operands they process).  
> 2. **Lexical Unit Convention**: In the current prototype input, parenthesized macro calls with arguments such as `(OuterQuantMacro 4Macro (1,2,3,4))` look like multiple tokens on the surface, but in the eventual constructed language this **corresponds to a single standalone word**; splitting it into parameterized syntax here is solely for convenience of microkernel parsing and macro testing.  
> 3. **String & Symbol Conventions**: Implementation details such as `"SET_TYPE"`, `"WRITE_TYPE"`, `"PERMUTE_TYPE"`, `"α0"`, `"β0"`, `"γ0"`, nested list numerals `0Macro`–`9Macro`, and string-spliced logical formulas are purely conventions of the current interpreter for convenient parsing and display, not the surface form of the future natural-like language.  
> 4. **Scope of v2.1**: This document covers only what is implemented in SML 2.1: lexical generation, unified quantification, decoupled construction and merging, permutation scheduling, cross-clausal anaphora, and writer macro prototypes. **Common generalized quantifier macros, negation mechanisms, and adjectives/adverbs are not yet finalized or are temporarily deferred in this version** and are omitted here.

---

## Contents
1. [Core Components and Dual-Stack Division of Labor (`OS` vs `QS`)](#1-core-components-and-dual-stack-division-of-labor-os-vs-qs)
2. [Nominal-Predicative Parity and Typed Dispatch on `WS`](#2-nominal-predicative-parity-and-typed-dispatch-on-ws)
3. [Quantification & Composition: Relation Generation, Stepwise Quantification, and One-Step Host Quantification](#3-quantification--composition-relation-generation-stepwise-quantification-and-one-step-host-quantification)
4. [Dynamic `QS` Permutation Pipeline (Permutation Macros)](#4-dynamic-qs-permutation-pipeline-permutation-macros)
5. [Cross-Clausal Anaphora and Named Quantification (`EM` Map)](#5-cross-clausal-anaphora-and-named-quantification-em-map)
6. [`QuantifierMacro` and `XXWriteMacro` (Prototype)](#6-quantifiermacro-and-xxwritemacro-prototype)

---

## 1. Core Components and Dual-Stack Division of Labor (`OS` vs `QS`)

At a macro level, SML 2.1 is driven by **1 number stream (`NS`), 4 working stacks (`IS`, `QS`, `WS`, `OS`), and 6 associative maps**:

```text
                    ┌─────────────────────────────────┐
                    │       NS (Natural ID Stream)     │
                    └────────────────┬────────────────┘
                                     │ Allocates fresh entity ID x
                                     ▼
 ┌───────────────────────┐   ┌───────────────────────┐   ┌───────────────────────┐
 │  QS (Quant Scope Stk) │   │   WS (Typed Wait Stk) │   │  OS (Arg/Formula Stk) │
 │ Controls closure time │◄─►│ Stages quant/var/perm │◄─►│ Supplies args & holds │
 │ & scope nesting       │   │ macros                │   │ formulas in reduction │
 └───────────┬───────────┘   └───────────┬───────────┘   └───────────┬───────────┘
             │         ▲                 │                           │
             │         │ (VarCloseMacro) │ (Typed tag dispatch)      │
             ▼         │                 ▼                           │
       ┌───────────────┴───┐    ┌─────────────────────────┐          │
       │ EM (Bidir Env Map)├───►│ RelGen / Quant Pipeline │◄─────────┘
       │ Cross-clause ref  │    └────────────┬────────────┘
       │ & named quant     │                 │ Inner/OuterQuantMacro or Inner/OuterMergeMacro
       └───────────────────┘                 ▼
                                ┌─────────────────────────┐
                                │ Write IM[host]/OM[host] │
                                │ Host stays atop QS & OS │
                                └─────────────────────────┘
```

* **Stack Responsibilities**:
  * **`IS` (Input Stack)**: Pops instructions and macro expansions sequentially from left to right.
  * **`NS` (Number Stream)**: Supplies monotonically increasing strings `"0"`, `"1"`, `"2"`, ... as unique entity IDs.
  * **`QS` (Quant Stack)**: Holds entity IDs that have **not yet undergone quantifier closure**, governing when variables are folded and destroyed as well as scope nesting order.
  * **`WS` (Wait Stack)**: Holds modifier operators waiting to be triggered by subsequent entities, variable references, or quantification operations (LIFO).
  * **`OS` (Output / Workspace Stack)**: Serves as immediate workspace, **active argument supply stack**, and **intermediate formula carrier stack**, supplying predicate arguments to assemble situation tuples and holding logical formulas during stepwise quantification.
* **Core Insight — Division of Labor between `QS` and `OS`**:
  `OS` handles **thematic role binding and intermediate formula assembly** (which predicate consumes an entity as an argument, which slot it fills, and carrying relational tuples or propositions awaiting closure), while `QS` handles **quantificational scope and variable lifetime** (when an entity is closed into which host's restrictor or nuclear scope). An entity can remain on `QS` awaiting outer quantification even after being consumed from `OS`; conversely, it can temporarily leave `QS` into `EM` via `PreVarMacro` / `PostVarMacro` so it can re-enter `OS` multiple times, return to `QS`, or be quantified directly by name.
* **The 6 Entity Attribute Maps** (keyed by entity ID strings):
  * `SM` (base set name, e.g., `"donkey"`, `"beat"`, `"Ω"`);
  * `AM` (arity/valence; `0Macro` displays as `0` for individual nouns or 0-ary base sets, `1Macro`/`2Macro`... display as `1`/`2`... for predicates of corresponding valence);
  * `IM` (restrictor expression, holding inner-mode modifiers and relative clause conditions);
  * `OM` (nuclear scope expression, holding outer-mode declarative propositions);
  * `QM` (quantifier/writer pipeline, defaulting to `"exist"` when empty `[]`);
  * `EM` (bidirectional environment map, `entity ID ↔ variable alias`, used for cross-clausal anaphora and named quantification).

---

## 2. Nominal-Predicative Parity and Typed Dispatch on `WS`

### 2.1 `SetMacro` (Uniform Generation of Nouns and Predicates)
* **Syntax**: `(SetMacro count set_name)` (e.g., `(SetMacro 0Macro donkey)`, `(SetMacro 2Macro beat)`).
* **Macro Behavior**:
  1. Pops a fresh entity ID `x` from `NS`;
  2. Initializes attributes: `SM[x] ← set_name`, `AM[x] ← count`, `IM[x] ← []`, `OM[x] ← []`, `QM[x] ← []`;
  3. Pushes `x` onto **both `QS` and `OS`**;
  4. Pushes the type tag `"SET_TYPE"` onto `OS` and invokes `BindMacro`. Once waiting operators on `WS` finish processing (or if `WS` is empty), the tag is dropped and `x` remains atop `OS`.

### 2.2 Typed Dispatch Mechanism on `WS`
All waiting macros (`QuantifierMacro`, `XXWriteMacro`, initial binding of `PreVarMacro`, `VarCloseMacro`, `VarQuantMacro`, and all `Permutation Macros`) push themselves onto `WS` upon execution. When a subsequent operation triggers the dispatch chain (`#BindMacro`) with a specific tag, the system inspects `WS` from top to bottom:

| Tag Type | Trigger Source | Matchable `WS` Operators | Post-Match Behavior |
| :--- | :--- | :--- | :--- |
| **`SET_TYPE`** | `SetMacro`, `RelGenMacro` (creating `Ω`), `Pre/PostVarMacro` (re-reference), `ClearWriteMacro` | `QuantifierMacro`, `XXWriteMacro`, `PreVarMacro` (initial), `VarCloseMacro`, `VarQuantMacro` | Consumes the operator; depending on operator type, either continues passing `SET_TYPE` / `WRITE_TYPE` down `WS` or stops propagation |
| **`WRITE_TYPE`** | Converted and passed on by `Prop/Set/VarWriteMacro` | `QuantifierMacro`, `XXWriteMacro`, `PreVarMacro` (initial), `VarCloseMacro`, `VarQuantMacro` | Same as above (`QuantifierMacro` takes the `WriteConcatMacro` branch under this tag) |
| **`PERMUTE_TYPE`** | `QuantMacro`, `InnerQuantMacro`, `OuterQuantMacro` | `Permutation Macros` | Consumes the permutation macro, rewrites the permutation tuple (and optionally the count), and continues passing `PERMUTE_TYPE` |

* **Halt on Mismatch & Preventing Accidental Capture**: As soon as a waiter of an incompatible type is encountered (e.g., `"PERMUTE_TYPE"` encountering a `QuantifierMacro` below), the dispatch chain terminates immediately and discards the current tag; unmatched waiters stay untouched on `WS` until their intended trigger arrives.
* **Word-Order Direction**: Because execution runs left to right and `WS` is a LIFO stack, waiting macros must appear to the **left** of their target action; when multiple compatible operators target the same item, the one **closest to the target (rightmost)** executes first.

---

## 3. Quantification & Composition: Relation Generation, Stepwise Quantification, and One-Step Host Quantification

SML 2.1 offers two mutually compatible ways to compose quantified formulas: either using **`QuantMacro`** together with **`VarQuantMacro`** and **`InnerMergeMacro` / `OuterMergeMacro`** to split "formula construction, stepwise closure, and host merging," or using **`InnerQuantMacro`** and **`OuterQuantMacro`** to perform the entire sequence in one step.

### 3.1 Fundamental Atomic Steps (`RelGenMacro` and `QuantExecMacro`)
* **`RelGenMacro`**:
  1. Pops the predicate entity `p` from top of `OS` and reads its arity `k = AM[p]`;
  2. Creates a fresh situation entity `e` (equivalent to `(SetMacro 0Macro Ω)`): `e` enters the top of `QS` and triggers `WS` with `"SET_TYPE"` (thus any `QuantifierMacro` or `PreVarMacro` immediately to the left of the quantification operator binds directly to this new situation `e`);
  3. Pops `k` argument entities from `OS` and assembles them into a fixed-valence tuple left atop `OS`:
     ```text
     <αe, αp, α_arg1, ..., α_argk>
     ```
     *Note: Because `OS` is LIFO, arguments generated later (closer to the predicate on the left) are popped first and appear earlier in the tuple, while earlier arguments appear toward the end (e.g., `Obj Subj Pred` produces `<α3, α2, α1, α0>`).*
* **`QuantExecMacro`**:
  Takes an entity `x` at the top of `OS` and the scope expression `C` underneath it, performing one step of quantifier wrapping:
  1. If `OM[x]` is non-empty, conjoins it with the current scope `C`;
  2. If `IM[x]` is non-empty, wraps the set as `{βx ∈ SM[x] | IM[x]}` and replaces open variable `αx` with inner variable `βx` inside `IM[x]`; if `IM[x]` is empty, uses `SM[x]` directly;
  3. If `QM[x]` is empty, falls back to existential wrapping `exist(γx, set, current_scope)`; if `QM[x]` is non-empty, expands using the quantifier or writer pipeline stored in `QM[x]`; in both cases, replaces `αx` in the current scope with the corresponding outer variable (default `γx`);
  4. Deletes all records of `x` from `SM`, `AM`, `IM`, `OM`, and `QM`, leaving the updated expression atop `OS`.

### 3.2 Decoupled Construction and Host Merging (`QuantMacro`, `InnerMergeMacro`, `OuterMergeMacro`)
* **`QuantMacro count perm`**:
  Separates "tuple construction + permuting and closing the top `count` entities of `QS`" from merging into a host:
  1. Pushes `perm`, `count`, and `"PERMUTE_TYPE"` onto `OS` to trigger `WS` and execute any permutation macros at the top of `WS`;
  2. Invokes `RelGenMacro` to create situation `Ω` and place the relational tuple atop `OS`;
  3. Reorders the top elements of `QS` using the resulting permutation;
  4. Pops `count` entities sequentially from `QS` and applies `QuantExecMacro` to wrap layers around the formula atop `OS` (the 1st popped entity sits innermost, and the `count`-th sits outermost), leaving the resulting formula atop `OS`.
  * **Construction-Only Usage `(QuantMacro 0Macro ())`**: When `count` is `0Macro` and `perm` is `()` (with no count-modifying permutation macros before it), 0 elements are permuted and 0 entities are closed; it simply creates situation `Ω` (remaining atop `QS`) and leaves the bare relational tuple atop `OS`, after which `VarQuantMacro` can close each variable by name in any desired order.
* **`InnerMergeMacro` and `OuterMergeMacro`**:
  Consumes the formula `F` atop `OS`, pops the top host entity `D` from `QS`, calls `MergeMacro` to conjoin `F` into `IM[D]` (`InnerMergeMacro`) or `OM[D]` (`OuterMergeMacro`), writes it back to `D`, and **pushes `D` back onto both `QS` and `OS`**.

### 3.3 One-Step Host Quantification (`InnerQuantMacro` and `OuterQuantMacro`)
**`InnerQuantMacro count perm`** and **`OuterQuantMacro count perm`** bundle "construction, keeping 1 host, closing the remaining variables, and writing into the host" into a single operator:
1. Unpacks and decrements `count` by 1 (`count - 1`, the number of entities to fold, leaving `1` as the host), and pushes `perm` with `"PERMUTE_TYPE"` onto `OS` to execute permutation macros atop `WS`;
2. Calls `RelGenMacro` to create situation `Ω` and build the relational tuple;
3. Permutes the top of `QS` using the final permutation (`1` corresponds to the top of `QS`), then pops the new top element as **host `D`**;
4. Pops `count - 1` entities sequentially from `QS` and runs `QuantExecMacro` on each (position `2` in the permutation sits innermost; position `count` sits outermost);
5. Conjoins the resulting formula into `IM[D]` (`InnerQuantMacro`) or `OM[D]` (`OuterQuantMacro`) via `MergeMacro`, and finally **pushes `D` back onto both `QS` and `OS`** for further composition.

### 3.4 Unified Expression of Three Syntactic Constructions
* **Ordinary Declarative Clauses**: Use `OuterQuantMacro` (placing the newly created situation `Ω` at position `1`, e.g., `(1,2,3,4)`), or close propositions on `OS` via `QuantMacro` / `VarQuantMacro` and write into situation `Ω`'s `OM` with `OuterMergeMacro`.
* **Relative Clauses & Nominal Modification**: Use `InnerQuantMacro` (moving the modified target noun to position `1` as host via `perm`, e.g., `(4,1,2,3)`), or write a closed subclause formula into the top-of-`QS` noun host's `IM` with `InnerMergeMacro`. When the main clause later closes that noun, its `IM` automatically forms the restricted set `{β ∈ S | subclause_condition}`.
* **Event Modification & Clausal Coordination**: Because host situation `Ω` remains atop `QS` and `OS` after its clause finishes, subsequent clauses can pass multiple clause situations as ordinary arguments to a connective predicate (such as the `2Macro` predicate `imply`), or attach extra conditions to an existing main situation's `IM` via `InnerQuantMacro` or `InnerMergeMacro`.

---

## 4. Dynamic `QS` Permutation Pipeline (Permutation Macros)

Permutation macros reside on `WS` and match `"PERMUTE_TYPE"` to dynamically rewrite the `perm` tuple and `count` of the immediately following `QuantMacro`, `InnerQuantMacro`, or `OuterQuantMacro`:

| Macro Name | Transformation on `perm` `(α1, α2, ..., αn)` | Effect on Pending Quant Count `B` |
| :--- | :--- | :--- |
| **`SwapPermMacro`** | Swaps ends: `(αn, α2, ..., α1)` | Unchanged |
| **`LeftPermMacro`** | Rotates left: `(α2, ..., αn, α1)` | Unchanged |
| **`RightPermMacro`** | Rotates right: `(αn, α1, α2, ...)` | Unchanged |
| **`TopPermMacro`** | Appends new bottom slot: `(α1, ..., αn, 1+n)` | Unchanged |
| **`BottomPermMacro`** | Prepends `1` and increments all others: `(1, 1+α1, ..., 1+αn)` | Unchanged |
| **`SideTopPermMacro`** | Same as `TopPermMacro` | **Count + 1** |
| **`SideBottomPermMacro`** | Same as `BottomPermMacro` | **Count + 1** |

* **Count Notes**:
  * In `InnerQuantMacro` and `OuterQuantMacro`, the call argument `count` represents the total number of participating entities on `QS` (`1` host + `count - 1` quantified entities), so the count `B` passed into the permutation chain is `count - 1`. In `QuantMacro`, `B` equals the call argument `count` directly (applying `TopPermMacro` or `BottomPermMacro` to `()` yields `(1)`, and applying side-effecting permutation macros to `0Macro` yields `1Macro`).
  * The number of entities quantified from `QS` does not have to equal the number of arguments consumed from `OS` (`1 + AM[predicate]`). Whenever some entities are parked in `EM`, closed earlier, or remain unclosed as outer hosts, those two counts can differ.

---

## 5. Cross-Clausal Anaphora and Named Quantification (`EM` Map)

For entities shared across multiple clauses, or entities whose closure order one wishes to specify explicitly by name without computing `QS` permutations, SML 2.1 provides two pairs of variable macros backed by the bidirectional Environment Map `EM`:

### 5.1 Binding and Cross-Clausal Reference (`PreVarMacro` and `PostVarMacro`)
Both macros use `MapCheckMacro` to test whether `var_name` is already registered in `EM`, differing only in **when initial binding happens**:
* **`PreVarMacro var_name`** (forward intercepting binding):
  * **First occurrence (not in `EM`)**: Pushes a waiter onto `WS` (matching `["SET_TYPE", "WRITE_TYPE"]`, chained downward). When the immediately following `SetMacro` (or `RelGenMacro` creating `Ω`) emits its tag, pops the new entity `x` **off the top of `QS`**, writes bidirectional entries `x ↔ var_name` in `EM`, and keeps propagating the original type tag. `x` stays on `OS` to participate in current-clause predicate construction.
  * **Subsequent occurrences (already in `EM`)**: Looks up `x` directly from `EM`, pushes `x` and `"SET_TYPE"` onto `OS`, and invokes `BindMacro`. If `WS` has no matching waiter, this pushes `x` back onto `OS` as an argument; if `QuantifierMacro`, `VarCloseMacro`, or `VarQuantMacro` sits to its left, they are triggered in sequence.
* **`PostVarMacro var_name`** (backward popping binding):
  * **First occurrence (not in `EM`)**: **Does not enter `WS`**; instead, immediately pops the already-created entity `x` from the top of `QS` (such as a host situation `Ω` just left by `InnerQuantMacro`, or a noun just created by `SetMacro`) and writes bidirectional entries `x ↔ var_name` in `EM`, leaving `OS` untouched.
    * *Usage note: Because initial binding via `PostVarMacro` does not trigger `WS`, any quantifier for this entity must be attached when the entity is created, or later when closing it via `VarQuantMacro` / `VarCloseMacro`.*
  * **Subsequent occurrences (already in `EM`)**: Behaves identically to `PreVarMacro`, looking up `x` and triggering `#BindMacro` with `"SET_TYPE"`.

### 5.2 Returning to `QS` vs Direct Named Quantification (`VarCloseMacro` and `VarQuantMacro`)
Once cross-clausal references to a shared variable are finished, there are two ways to close it (both triggered by a re-reference via `Pre/PostVarMacro`, with optional `QuantifierMacro` or `XXWriteMacro` placed to the left):

1. **Return to `QS` for permutation closure (`VarCloseMacro`)**:
   `VarCloseMacro [optional QuantifierMacro] (Pre/PostVarMacro var_name)`
   * The re-referencing `(Pre/PostVarMacro var_name)` emits `x` and `"SET_TYPE"`;
   * If a `QuantifierMacro` sits to the left, it writes `QM[x]` and keeps propagating `"SET_TYPE"`;
   * `VarCloseMacro` then pushes `x` back onto the top of `QS`, deletes both directions of the `EM` mapping, and halts downward propagation (without leaving an extra `x` on `OS`). Thereafter `x` can be folded along with `QS` by an outer `QuantMacro` or `Inner/OuterQuantMacro`.
2. **Quantify directly by name without returning to `QS` (`VarQuantMacro`)**:
   `VarQuantMacro [optional QuantifierMacro/WriteMacros] (Pre/PostVarMacro var_name)`
   * The re-referencing `(Pre/PostVarMacro var_name)` emits `x` and `"SET_TYPE"`, passing through any optional `XXWriteMacro` / `QuantifierMacro` to configure `QM[x]`;
   * `VarQuantMacro` then triggers **without routing through `QS`**, directly calling `#QuantExecMacro` with `x` to wrap one quantifier layer around the formula currently atop `OS`, while deleting the bidirectional `EM` entries and all map records of `x`, and halting propagation.

### 5.3 Typical Workflow for Decoupled Construction and Quantification
Combining `Pre/PostVarMacro`, `QuantMacro`, `VarQuantMacro`, and `Inner/OuterMergeMacro` eliminates the need to calculate high-arity `QS` permutations:
1. When constructing arguments or subclauses, park shared entities and clause situations in `EM` via `Pre/PostVarMacro`;
2. Build the core relational formula atop `OS` with `(QuantMacro 0Macro ())` (or a `QuantMacro` that closes only local unshared predicates);
3. From innermost to outermost logical scope, write `VarQuantMacro [QuantifierMacro] (Pre/PostVarMacro var_name)` sequentially to wrap each `EM` variable onto the formula atop `OS`;
4. Finally, invoke `OuterMergeMacro` or `InnerMergeMacro` to merge the closed formula into the host situation or host noun currently atop `QS`.

---

## 6. `QuantifierMacro` and `XXWriteMacro` (Prototype)

### 6.1 `QuantifierMacro`
* **Syntax**: `(QuantifierMacro quant_name)`.
* **Behavior**:
  * When matching `"SET_TYPE"`, stores `QuantifierCoreMacro` into `QM[x]`, wrapping the standard restricted form upon expansion as `quant_name(γx, set, scope)`, and keeps propagating `"SET_TYPE"`.
  * When matching `"WRITE_TYPE"`, appends `QuantifierWriteCoreMacro` to the end of the `QM[x]` pipeline via `WriteConcatMacro`, using the custom-written values as arguments to output `quant_name(variable, set, scope)`, and keeps propagating `"WRITE_TYPE"`.

### 6.2 `XXWriteMacro` (Prototype Stage)
SML 2.1 includes four low-level write macros in its macro library as experimental prototypes for custom quantifier rewriting:
* **`PropWriteMacro var`**: Substitutes open variable `αx` with the specified string inside the scope expression and pushes the modified scope to the bottom of the pipeline's OS arguments; converts the tag to `"WRITE_TYPE"`.
* **`SetWriteMacro`**: Pushes the base set name to the bottom of the pipeline's OS arguments; converts the tag to `"WRITE_TYPE"`.
* **`VarWriteMacro var`**: Pushes the specified variable name to the bottom of the pipeline's OS arguments; converts the tag to `"WRITE_TYPE"`.
* **`ClearWriteMacro`**: Resets `QM[x]` to `[]` and restores the type tag to `"SET_TYPE"`, isolating or clearing leftover writer state from outer layers.

*(Note: Common generalized quantifier macros, internal logical expansions of parameterized quantifiers, negation, and adjectives/adverbs are not yet finalized in v2.1; at this stage, `XXWriteMacro` serves mainly to validate the feasibility of the low-level rewrite pipeline.)*
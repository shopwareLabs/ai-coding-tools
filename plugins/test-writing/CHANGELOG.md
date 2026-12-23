# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed
- **`shared/mcpserver_core.sh` moves to bash-mcp-sdk v7.0.0**, up from v5.1.0, via `.github/scripts/vendor-mcp-sdk.sh` at the release pinned in the repository-level `.mcp-sdk.lock`.

### Fixed
- **A tool result larger than the operating system's argument limit no longer fails.** The handler passed the result to `jq` as a command-line argument, so a result of a few megabytes made `jq` fail with `Argument list too long` and the call produced no result. The result now goes to `jq` on stdin.
- **A log file that cannot be written no longer ends the server.** The handler prints `mcp: cannot write log file <path>` to stderr and keeps serving; `MCP_EXTRA_LOG_FILE` is handled the same way. A newline in a logged message is written as `\n`, so each message stays on one log line.

### BREAKING CHANGE
- **The vendored handler's startup floor rises from bash 4.1 to bash 5.1.** Under an older bash the `test-rules` MCP server refuses to start and prints `bash-mcp-sdk: bash 5.1 or newer is required; this shell reports <version>.` with the platform's install hint. The jq 1.7 floor is unchanged.
- **A successful tool result carries the tool's stdout alone.** The vendored handler kept a successful tool's stderr in the result; it now logs non-empty stderr at `WARN` as `Tool <name> wrote to stderr: <stderr text>`. A failing tool's result carries both streams, its stdout before stderr with one newline between them. A tool that wants a message in a successful response writes it to stdout.

## [5.2.1] - 2026-09-16

### Changed
- **`shared/mcpserver_core.sh` moves to bash-mcp-sdk v5.1.0**, up from v3.0.0, via `.github/scripts/vendor-mcp-sdk.sh` at the release pinned in the repository-level `.mcp-sdk.lock`.
- **The vendored handler now enforces a startup floor of bash 4.1 and jq 1.7.** Below either version the `test-rules` MCP server refuses to start and prints a message naming the floor it requires.

## [5.2.0] - 2026-09-05

### Removed
- **CONV-007 (test class member ordering) and MIGRATION-007 (assertSame over assertEquals in migration tests).** Both duplicate deterministic gates verified active in the target repository: php-cs-fixer's `ordered_class_elements` runs over `tests/` and its default group order covers all six of CONV-007's member slots (the `phpunit` group places setUp/tearDown ahead of test methods, and a `public static` provider sorts before private helpers), and phpstan-phpunit's `AssertEqualsIsDiscouragedRule` is active on every analyzed path including `tests/migration`. Same pattern as the CONV-015/UNIT-002 removals in 5.0.0. The unit-review catalog drops from 44 rules to 43.

### Fixed
- **UNIT-004 no longer prescribes remediations the PHPStan gate rejects.** A shared `createMock()` double whose sibling methods set expectations is exempt from the drop-`expects()` remedy (`NoCreateMockWithoutExpectationsRule` requires every method touching such a double to carry an expectation), UNIT-004 and UNIT-003 defer to that rule where it already reports a double, a cross-method `never()`/`once()` reachability pairing counts as the assertion that pins which branch ran, and the remediation notes quote the Shopware guideline's two stub-conversion gotchas (`->with()` exists on mocks only; a fixture-helper parameter takes `Foo&Stub`, not `MockObject`) that pass PHPUnit and fail only in PHPStan.
- **CONV-014 no longer relocates position-load-bearing assertions.** An assertion between two actions is intentional when moving it past the next action changes the observed value — reported at most as `consider`, with no relocation suggested — and the rule's own Fix example no longer moves an `assertCount` past a call that could mutate the counted collection.
- **DESIGN-003 detection compares assertions, not bodies.** Merging is safe only when neither test asserts the distinguishing detail, and a fold into an existing provider names that provider and respects its documented scope.
- **DESIGN-004 keeps boundary inputs whose distinctness the implementation deliberately erases** — the equivalence between them is itself the contract under test.
- **CONV-011 suppresses annotations that mechanically expand the method name**, decided by a deterministic camelCase-split comparison run before the finding is emitted.
- **The migration reviewing skill's `warnings` example matches CONV-014's semantics**: reorder-only, with empty `deleted_methods`/`removed_assertions`.

### Changed
- **CONV-005 is a `consider` rule with a single-category exemption.** A class deliberately holding one half of a split (for example only the error cases, with the happy paths in a sibling class) is no longer told to grow the categories it does not contain.
- **UNIT-001 findings name the enforcing mechanism** — return type, PHPStan level, constructor contract, or a named rule such as `NoCreateMockWithoutExpectationsRule` — so a partially wrong triviality premise is checkable before any assertion is removed.
- **CONV-017 reconciles with the guideline's `setUp()` stance.** State reused across test methods stays in `setUp()`; the identity/accumulated-setup exemption applies only when the property is read more than once inside its single referencing method and those reads must observe the same instance.

### Added
- **Remediation invariant** in the three reviewing skills' output requirements and the four team-review prompt builders (reviewer, reconcile, red team, defense): a suggested fix never changes what an existing assertion pins and never introduces an assertion as a means of satisfying a structural, layout, naming, or style constraint; coverage-gap rules (MIGRATION-008, DESIGN-006, INTEGRATION-007) carry new assertions as the finding's explicit deliverable; deletions ride `removed_assertions`; re-expressing the same pinned fact (CONV-012's `assertSame` conversion) stays legal.
## [5.1.1] - 2026-09-05

### Fixed
- **A malformed defense stance no longer aborts the adversarial run.** A defense reconciler listing an adopted finding under both `adopted_new` and `findings` hit an integrity throw at the wave boundary that discarded every completed agent in the run. The duplicate entry is now skipped as an already-cast vote, `defensePrompt` states explicitly that the four response arrays are disjoint, and any defense stance entry failing an integrity guard takes the degrade-by-role path from `references/error-handling.md` instead of throwing: the entry is dropped, the finding it named keeps its prior consensus binding, and each drop is recorded in `red_team.defense_degraded` and rendered as a CAUTION block in the report.
- **A defender's re-characterization of a maintained finding now survives into the report.** The merge picked the descriptive owner by remediation length, so a defender correcting a finding's location, method, and remediation with a terser fix lost every corrected field back to the stale original. Maintained findings now merge through `recharacterize`, which makes the defender's payload the descriptive owner whenever it proposed a remediation; a payload without one keeps the original's fields so `current` and `suggested` still describe one change.

### Added
- **Deterministic manifest gate** (`workflow/verify-method-counts.sh`): before the Phase-1 manifest freezes, the skill re-extracts every entry's test method names from disk, replaces a mismatched `method_count`/`test_methods` with the extracted truth, logs each replacement, and fails hard on a corrupted entry instead of repairing it.
- **Deterministic evidence gate** (`workflow/verify-finding-evidence.sh`): before the Phase-5 merge, a kept finding whose non-empty `current` block does not occur in the target file under whitespace normalization is demoted to `contested` with an outcome naming the failed match, synced into `adversarial_input` so it never reaches the red team; findings that quoted no code are exempt.
- **Scrutiny labels**: every rendered finding carries `adversary-tested` or `consensus-only`, derived from which stage produced the finding's final state, so consensus-only findings are distinguishable from red-team-survived ones.
- **`references/fix-application.md`**: the contract for applying a report's remediations — verbatim `suggested` application, scoped self-review of the fix diff (redundancy, tautological tests, static gates), whole-suite-only mutation judgments, premise re-verification for `consensus-only` must-fix findings, and `git merge-base --is-ancestor` verification of reported commits.

## [5.1.0] - 2026-09-03

### Changed
- **`shared/mcpserver_core.sh` is now vendored from [shopwareLabs/bash-mcp-sdk](https://github.com/shopwareLabs/bash-mcp-sdk) at the release pinned in the repository-level `.mcp-sdk.lock`, instead of template-synced from `templates/mcp-shared/`.** Protocol changes go upstream, get released there, and land here through `.github/scripts/vendor-mcp-sdk.sh`; the protocol handler's test suites live upstream as well. It is the only shared module this plugin carries.
- **The vendored v3.0.0 argument validator enforces schema constraints the previous copy did not.** A declared `type` (including a union list of alternatives), `pattern`, array `items.type`/`items.enum`, and the numeric range bounds `minimum`/`maximum`/`exclusiveMinimum`/`exclusiveMaximum` are now checked on every `test-rules` call, with diagnostic precedence missing > unknown > type > pattern > range > items > enum. Arguments that violate a declared constraint now return an `isError` result instead of reaching the tool function. Calls that satisfy the declared schemas behave unchanged.

## [5.0.0] - 2026-08-31

### Removed
- **CONV-015 (`#[Package]` on test classes) and UNIT-002 (single `#[CoversClass]`)**. Both are enforced upstream — CONV-015 by Shopware's Danger rule `MissingPackageAttributeInTests` and PHPStan's `TestPackageMatchRule`, UNIT-002 by `SingleCoversClassInTests` and `CoversAttributeRule` — and this plugin does not re-check what a deterministic runner already surfaces. The generators still emit `#[Package]`, since generating code that passes those checks is a different job from re-implementing them. The unit-review catalog drops from 46 rules to 44.

### Added
- Every finding a reviewing skill or the team-reviewing workflow reports now carries **deletion accounting**: `deleted_methods` (the test methods a remediation removes entirely) and `removed_assertions` (`{assertion, covered_by_test}` pairs, naming the surviving test that still covers a dropped assertion, or the literal `none — coverage lost`).
- **Pre-review baseline**: each of the three reviewing skills accepts a `baseline` input (`pass` / `fail` / `unavailable`) — the file's test state before the review, supplied by the caller and never executed by this plugin — and reports it. A `fail` baseline raises a top-line entry and forces `ISSUES_FOUND` independent of the rule catalog.
- **`FAILED` is a reviewer stance's fourth status.** `REVIEWER_SCHEMA` gained `status` and `reason`, so a reviewer whose sub-skill could not complete its review reports that rather than returning an empty finding set indistinguishable from a clean file. A `FAILED` stance is excluded from consensus and makes the file `FAILED`, carrying the reason verbatim; it outranks every other status, a failing baseline included.
- Graphviz digraphs in the three reviewing skills and the adversarial reviewing skill, and `method` plus `implies_src_change` in all four finding contracts. The adversarial skill's `new_findings` contract now matches the workflow's `FINDING_PROPS` field for field.

### Changed
- **A finding is now identified as `${rule_id}|${method}`.** Identity was the rule id plus the finding's line rounded into a five-line bucket (`${rule_id}@${round(line/5)}`), so two reviewers reporting one defect more than a couple of lines apart fell into different buckets and became separate single-vote groups — and a single-vote group is contested and excluded from the report body. Line position no longer takes part at all: the same defect cited at `:43` and `:47`, quoted at three lines or thirty, or described in `summary` alone, is one finding and pools its votes. Two costs are accepted rather than mitigated. Two genuinely distinct defects citing the same rule in the same method merge into one record, and the merge is lossy on the descriptive side — the losing stance's `summary`, `current` and `title` are dropped, and on the fallback paths (the file-level union, a defense promotion) the pairing can invert, so one defect's remediation can render against the other's quoted code. Every remediation, location and deletion set does survive, in `suggested_variants` and `locations`. The second cost is vote inflation: the two reviewers read as two votes for the merged record, promoting it to `kept` on a majority neither defect earned alone. `class-level` findings collapse hardest, one bucket per rule per file.
- **A shard that loses reviewers now fails loudly instead of reporting a clean pass.** A review unit coming back with fewer than two live reviewer stances throws and fails the shard. With one stance every finding is a 1-of-1 minority routed to "excluded from body"; with zero the file renders `PASS` — a wrong answer no caller can tell from a right one. The wave circuit breaker never covered this case (its threshold does not trip on a one-file Track-A wave, which is six agents), so the floor lives at the merge.
- **A partial reconciliation pass is discarded rather than allowed to replace a unit's stances.** A pass returning fewer than two reconciler stances leaves the prior binding in place and logs what it dropped. Previously a pass that lost reviewers replaced a complete set of stances with a set too small to merge — so zero surviving reconcilers kept the run working while one aborted it.
- **A `FAILED` stance survives the adversarial stage.** The adversarial stage recomputes each file's verdict from the persisted failures rather than upgrading an unaddressed one to `PASS`.
- **Team-review finding headings drop their status suffixes in favour of fields.** A finding heading is now exactly `#### [RULE-ID] Title`; consensus, provenance, branch scope, arbitration, and source-change status — previously folded into the heading — render as `- **Field**: value` lines underneath instead.
- **The team-review finding schema gains `finding_id`, `deleted_methods`, `removed_assertions`, `suggested_variants`, and `locations`.** Every stance's distinct remediation and every distinct location it was reported at survives the merge instead of only the winning one.
- **The generators emit `#[Package]` on every generated test class**, taking the value from the covered class where it carries one and otherwise from the nearest mirrored `src/` directory, and reporting `none` rather than guessing where neither yields one. The migrating skill's audit report gains a per-file `Package:` field for that.
- **CONV-005 (test method ordering) drops from must-fix to should-fix**, and its category table becomes a first-match precedence list (error case, edge case, config, variation, happy path) so a name matching several rows — `testThrowsWhenNameEmpty` is both an error case and an edge case — resolves to one category. A finding now states the complete target method order rather than only the out-of-order pair; a method whose docblock records a required adjacency is not reordered; and the rule records its own gap: it orders the five categories relative to one another and defines no order within a category.
- **PROVIDER-002 constrains the suffix only.** `{descriptor}Provider`, with the descriptor's part of speech unconstrained — noun, adjective, and verb phrases alike. The previous rule required a present-tense verb start and named adjective and noun starts as violations, which flags noun-phrase providers that trunk uses throughout — `referencePriceCalculationProvider` (`tests/unit/Core/Checkout/Cart/Price/GrossPriceCalculatorTest.php`), `compareDataProvider` (`tests/unit/Core/Framework/Util/FloatComparatorTest.php`). `DataProvider` is an accepted spelling of the suffix. The unsourced "matches 78% of existing Shopware data providers" rationale is deleted rather than re-sourced.
- **UNIT-003 drops the parts PHPStan already reports** — the `Stub::method(): InvocationStubber` typing detail behind a `->with()` call on a stub, and the whole section on working around `shopware.createMockWithoutExpectations`. What remains is the judgement no analyser makes: prefer a real implementation, then a Shopware stub, then a mock, and pick `createStub()` or `createMock()` by what the test actually verifies. A double carrying `->with()` is a mock and gets an explicit `expects()`; UNIT-004 owns what happens when it has neither.
- **The rules that authorise deleting a test now have to name what survives it.** UNIT-001 gains a deletion-safety clause — a finding that deletes a test names, per removed assertion, the surviving test that covers it or states that nothing does, and a deletion never brings a class to zero test methods. DESIGN-004 groups by code path *and* by which object the assertions read (`input`, `return`, `both`), so two tests on one branch observing different contracts are no longer redundant, and it names the surviving row before any deletion proceeds. DESIGN-006 requires each edge or error case to name the production code whose removal would fail it — a case that discriminates nothing does not count toward the 20% threshold — and reports *not applicable* rather than satisfied where the source has no branch left to cover. DESIGN-004 and DESIGN-010 compose in a fixed order on shared provider rows: redundancy first, then guard isolation per survivor.
- **UNIT-004 sharpens the unguaranteed-callback case.** It now names the mechanism — `->method()` without `expects()` registers PHPUnit's default any-invocation matcher, which zero calls satisfy, so an uncalled method never runs the `->with(static::callback(...))` callback and the assertions inside it silently do not execute — and warns that the "drop `expects()`" remedy for call-count over-coupling must not be applied to a chain carrying `->with()`.
- **DESIGN-001 no longer governs `#[DataProvider]` bodies.** Each provider row drives its consuming test through one unconditional path, so conditional logic in a provider puts no branch in a test — carrying an axis into the provider is the sanctioned way to remove one. DESIGN-003 records that providers are `public static`, so `$this` is unavailable in a provider body and a case needing instance state is a separate test method.
- **CONV-017 and DESIGN-006 move to `review-unit: class-bodies`** (evaluated over every test body in the class together, never over one method) **and are excluded from scoped reviews** (`scoped-review: exclude` — both are whole-class concerns a method-scoped diff review cannot judge in isolation).
- **Integration and migration reviews load a composed per-type catalog** — their own rule group together with every `convention`, `design`, `isolation`, and `provider` rule whose `test-types` declares that type — instead of their own group alone. Their `get_rules` calls pass `test_type` and no `group`, and their inline-rules mode no longer filters the supplied text by `Group` — the text is already the composed catalog for the type, so every rule in it applies.
- **An integration test resolves its source set by directory mirroring in the team-review manifest, not by `#[CoversClass]`.** A missing `#[CoversClass]` no longer excludes a file from the manifest: unit and migration tests still resolve their SUT through it, while an integration test — which carries none by convention — mirrors `tests/integration/X/Y/` onto `src/X/Y/`, walking up one level at a time until a directory exists, and takes every `.php` file directly inside it as `source_paths`. A walk that reaches the `src/` root without finding one sets `ambiguous` with a reason instead of guessing a source size that would flip the track decision.
- **The five unit-generation templates carry an `@internal` docblock on every generated test class.** Shopware's PHPStan rule `shopware.internalClass` fails any class under a `\Tests\` namespace without it; the migration and integration templates already had it. Where the templates gained the `Shopware\Core\Framework\Log\Package` import, neighbouring imports were reordered so the block stays alphabetical.
- **The generation skills derive a missing `#[Package]` value from the mirrored `src/` directory.** Integration and migration generation previously defaulted a missing value to `'framework'`; unit generation set no package value at all.
- **`build_rule_package`'s `review_unit` parameter is validated.** It was a free-form string with no `enum` and no `pattern` — the one filter on either tool that accepted anything — because it has to admit a comma-separated list the single-value enum could not express. It now carries `^(method|class-structure|class-bodies)(,(method|class-structure|class-bodies))*$`, admitting a list such as `class-structure,class-bodies` while rejecting globs, `/`, spaces, and unknown members. `get_rules` keeps its single-value enum.
- **An unrecognised `review_unit` member is refused by name** instead of silently narrowing the rule selection to nothing; members are trimmed before validation, so surrounding whitespace normalizes rather than failing. The CSV membership helper no longer glob-expands caller input against the server's working directory.
- Synced `shared/mcpserver_core.sh` with `templates/mcp-shared/mcpserver_core.sh`, whose `validate_tool_arguments` now enforces `type`, `pattern`, and array `items` (both `items.type` and `items.enum`) in addition to `required`, `additionalProperties: false`, and `enum`.
- The server's `instructions` string describes both tools.

### Fixed
- **INTEGRATION-002's collaborator test read `#[CoversClass]` targets, which integration tests carry none of by convention** — the rule could never actually resolve a primary collaborator to check against. It now reads the resolved source set (every `.php` file directly inside the `src/` directory the test's path mirrors) plus the direct constructor dependencies of those classes.
- **ISOLATION-005 declared `test-types: all` without applying to integration or migration tests** — its mock-the-slow-operations remedy is a unit-test concern, and integration tests are already constrained by INTEGRATION-002's ban on mocking the SUT's primary collaborators. Narrowed to `test-types: unit`, so composing the integration and migration catalogs (see Changed) does not load it against a test type it cannot evaluate.
- **`red_team.change_rate` was the literal `0`** — the report printed "0%" after every adversarial run, whatever the red team achieved. It is now a real share: of the distinct findings the red team put to the defense wave (a challenge, a resurrection, or a new finding, deduped per file across the K lens adversaries as `${path}|${kind}|${finding_id}`), the fraction the defense wave actually moved. A landing counts only when the red team proposed that key, so the landed set is a strict subset by construction and the value cannot exceed 100%. The existing counters are not used as the two sides: `challenges_made` counts one entry per lens adversary while `resurrections` counts a promoted finding once, and `challenges_overturned` counts only must-fix overturns, so a ratio over them would be fabricated. The value is `null`, never `0`, on an empty denominator — `0%` reads as "the red team proposed things and none landed". A new `resurrections_attempted` counter reports what the red team proposed alongside the `resurrections` the defense accepted.
- **Informational findings raised the file's status.** `INTEGRATION-008`'s placement hint is `consider` and status-neutral by contract, but the team review escalated on it — one clean integration test read `PASS` to `phpunit-integration-test-reviewing` and `NEEDS_ATTENTION` to the team review. Only must-fix and should-fix findings move the status now.
- **Agent output could overwrite the workflow's reviewer label**, which is the consensus vote key. `REVIEWER_SCHEMA`, `RECONCILE_SCHEMA`, and `DEFENSE_SCHEMA` no longer declare a `reviewer` property; the workflow assigns it, and the defense schema's `path` likewise.
- **The universal agent guardrail ordered every agent to read the test file, contradicting digest mode**, which exists precisely so an oversized class is never opened. The directive is now a parameter of the guardrail builder, and the digest prompt names the route that actually put the unit on the digest track.

## [4.2.5] - 2026-08-27

### Fixed
- **A caller-supplied `ids` value was glob-expanded against the working directory.** `tool_get_rules` split the comma-separated list with an unquoted expansion, so an id carrying a glob character was matched against the filesystem the server runs in — the user's project root — and could resolve to unrelated filenames instead of being treated as a rule id. The split now runs with pathname expansion disabled and restores it afterwards, so `ids=CONV-*` is reported as not found under that literal name. Every `echo` in the file is now `printf`, since the values being emitted are caller-supplied and captured command output.
- **The id split re-enabled pathname expansion instead of restoring it.** The first fix bracketed the loop with `set -f` and a bare `set +f`, which forces globbing back ON for a caller that had deliberately turned it off. Every production call site is a command substitution, so the leak died with the subshell, but that is a property of the call sites rather than of the function. It now uses `local -`, which restores the caller's option set on return.
- **`_render_rules` could render nothing and still report success.** Its `_strip_frontmatter` call was unguarded, and because `mcpserver_core.sh` dispatches tool functions on the left of `||`, errexit is disabled for the whole call graph — a failure to strip a rule's frontmatter produced an empty body that was concatenated into the output as though the rule had rendered. The call is now guarded explicitly and fails the render.
- Synced `shared/mcpserver_core.sh` with `templates/mcp-shared/mcpserver_core.sh`, whose `validate_tool_arguments` previously returned success for any `arguments` value that was not a JSON object: the jq pipeline ended in `|| true`, so `$args | keys` failing on a string, array, or null was masked and every schema constraint was skipped. For the `test-rules` server this meant the enums on `group`, `test_type`, `test_category`, `scope`, `enforce`, and `review_unit` — enforced since 4.2.3 for object arguments — were bypassable by sending a non-object instead. Non-object arguments are now rejected by name and type.
- **`ids` of `","` aborted the server on bash 4.0 through 4.3.** The id list expands as `"${target_ids[@]}"`, and an empty array under `set -u` aborts before bash 4.4. A value that splits to no usable id reached it empty, so instead of the "no valid IDs provided" refusal that 4.4 and later return, older interpreters died with an unbound-variable error. The expansion now uses the `${arr[@]+…}` guard the sibling scripts already use. Verified only that 3.2 aborts without the guard and 5.3 behaves correctly with it; no 4.0-4.3 interpreter was available to test against.
- This server's minimum bash version is **4.4**, not the 4.0 the other MCP servers need. `declare -gA` in `lib/common.sh` has required 4.2 since it was introduced, and the `local -` used above to restore the caller's globbing setting requires 4.4. Both boundaries confirmed against the bash maintainer's NEWS. The project's stack documentation understated this as "4+" and now records the split.

## [4.2.4] - 2026-08-26

### Removed
- **UNIT-006** (legacy `Generator::createSalesChannelContext()`) removed: Shopware deleted that method in February 2025 with the checkout deprecation cleanup, and `Generator` now declares only `generateSalesChannelContext()`. The rule targeted nothing else, so it could never fire, while `createSalesChannelContext()` methods on unrelated classes (`SalesChannelApiTestBehaviour`, `StorybookService`) left it a false-positive risk. The unit-review catalog drops from 47 to 46 rules.
- **PROVIDER-003** loses its static-data-provider clause: PHPUnit 11 throws `InvalidDataProviderException` before the test runs, and phpstan-phpunit's `DataProviderHelper` reports the same condition with an auto-fix, for both the `@dataProvider` annotation and the `#[DataProvider]` attribute. The rule keeps the `yield`-versus-`return []` and `iterable` return-type shape, which no tool checks.
- **CONV-004** loses its `static::`-versus-`$this->` assertion clause and is retitled *Expectation Method Call Style*: php-cs-fixer's `php_unit_test_case_static_method_calls` rewrites every `assert*` call to `static::` mechanically, since the Shopware config sets no `call_type` override and its `methods` map is an exception list pinning only the seven invocation matchers to `$this`. The `expect*` family is absent from that fixer's method list, so `static::expectException()` survives ECS unreported — that concern becomes the rule body.
- The "Missing final keyword" row is gone from the generation skill's ECS error map (`validation-error-mapping.md`). No `final_*` fixer is enabled in Shopware's `.php-cs-fixer.dist.php`, and the only related fixer the `@Symfony:risky` set carries, `no_unneeded_final_method`, strips redundant `final` rather than adding it. Nothing else reports the condition, so the row is removed rather than reattributed.

### Fixed
- CONV-004, CONV-012, DESIGN-002, and DESIGN-005 no longer present `assertEquals` on same-type scalars as the correct form, and CONV-012 maps `===` to `assertSame` and `!==` to `assertNotSame` instead of the equality assertions. phpstan-phpunit's `AssertEqualsIsDiscouragedRule` flags exactly that shape and auto-fixes it to `assertSame`; it is active in Shopware because `rules.neon` tags it conditionally on `%strictRulesInstalled%` and `%featureToggles.bleedingEdge%`, and both hold. The rules were teaching a shape the toolchain rewrites on the first PHPStan run.
- The integration message-handler pattern dispatches through `messenger.bus.test_shopware` instead of `messenger.bus.shopware`, in both `source-analysis.md` and the generation template. No service named `messenger.bus.shopware` exists in Shopware: the application bus is `messenger.bus.default`, and tests reach it through the `TraceableMessageBus` that `services_test.php` registers over `messenger.default_bus`, which is what `QueueTestBehaviour` fetches. A generated test taking the bus branch previously died on a container lookup before its first assertion.

## [4.2.3] - 2026-08-21

### Fixed
- Synced `shared/mcpserver_core.sh` with `templates/mcp-shared/mcpserver_core.sh`, whose `validate_tool_arguments` now rejects a tool-call argument that falls outside a parameter's declared `enum`. Previously only `required` and unknown properties were checked, so an out-of-enum value was dispatched to the tool. This changes behavior for the `test-rules` server: `get_rules` and `build_rule_package` declare enums on `group`, `test_type`, `test_category`, `scope`, `enforce`, and `review_unit`, and a value outside a declared set is now refused by name before the tool runs instead of silently selecting nothing. A caller that previously received an empty rule selection from a misspelled filter now gets an error naming the parameter, the value received, and the allowed values.

## [4.2.2] - 2026-07-13

### Changed
- The `phpunit-test-team-reviewing` skill no longer grants the `mcp__plugin_gh-tooling_gh-tooling` MCP tool — the gh-tooling plugin left this marketplace for the standalone `github-agent-tools` marketplace (as `github-mcp`). PR-based review input is resolved via whatever GitHub access the session has (the `gh` CLI or any GitHub MCP server), which the skill's input-resolution prose already assumed. No change to the review workflow.

## [4.2.1] - 2026-07-06

### Removed
- **UNIT-005** (createMock vs createStub) and **CONV-018** (expectExceptionObject for factory exceptions) removed: both concerns are now enforced deterministically by Shopware core PHPStan rules added in 2026 — `NoCreateMockWithoutExpectationsRule` (createMock without `expects()` → createStub) and `NoExpectExceptionMessageRule` (bans `expectExceptionMessage()` core-wide → expectExceptionObject). Running PHPStan is cheaper and authoritative, so duplicating those checks as LLM review rules added cost without signal. The unit-review catalog drops from 49 to 47 rules.

### Fixed
- Generation templates and CONV-009's "Fix 2" no longer emit `expectExceptionMessage()`, which is banned by the core PHPStan rule `NoExpectExceptionMessage` (soft-deprecated in PHPUnit 13.2). The no-factory exception path now constructs the exception and asserts it via `expectExceptionObject(new X('message'))` (`exception-patterns.md`, category-a/b/e templates, `essential-rules.md`, `mocking-patterns.md`). CONV-009 (type-only weak exception assertion) is retained — PHPStan does not enforce that concern.
- UNIT-004 drops its `any()`-matcher aside (now enforced by the core `NoAnyInvocationMatcherRule`); its call-count over-coupling and silent-callback concerns are retained.

## [4.2.0] - 2026-07-04

### Added
- The team review runs as a **campaign of sequential workflow launches** instead of one monolithic run. The committed workflow script gains a manifest `mode` switch: `review` (Waves 0–1 + widening + consensus per shard), `adversarial` (red team + defense + arbitration over persisted consensus), and `signals` (cross-file consistency + adoption over the whole changeset, no rule catalogs). The skill drives the sequencing and persists every stage result to a campaign directory on disk, so a later session resumes the campaign by launching only the stages without a persisted result. Motivated by a measured 54-file run: 68% of 3,867 agent executions produced no surviving report because one oversized run projected 1,090 agents against the engine's 1,000-agent lifetime cap — which cached replays also consume, so resume could never rescue it.
- **Shard plan** (SKILL Phase 2): the dry-run projection now returns per-preset `review_agents_bound`, `adversarial_agents_bound`, and `per_file` shard weights; when the chosen preset's review bound exceeds `S_max` (250 agents), the skill partitions the manifest round-robin by descending weight into shards that each fit one run (~75 min, one usage-limit window). Files never straddle shards.
- **Adversarial gate** (SKILL Phase 6): the review stage exports its red-team skip signal (`summary.adversarial_gate`: zero kept findings, or peer concession ≥ 50%) plus kept/contested totals; the opus-priced adversarial stage launches only after an explicit user decision informed by those numbers and the projected agent bound. Each review file result carries an `adversarial_input` payload (kept/contested, reconciliation record, Wave-0 impressions) — the adversarial run consumes it from disk, so a storm in one stage can no longer invalidate another stage's journal.
- **Wave-level circuit breaker**: a wave of ≥ 8 agents losing ≥ 30% to terminal deaths halts the run at the wave boundary with a structured partial result (`partial: true`, `halted_at`, completed files, unprocessed files) instead of building consensus from degraded peer sets — the mechanism that previously poisoned journals and made resumes re-run most of the pipeline. Retries are suppressed after 8 consecutive terminal deaths (a usage-limit storm burned 852 dead retry agents in one measured run), and the in-script retry budget drops to one attempt, which carries the degraded payload when one is defined.
- **Pre-flight cap assert**: every mode computes its own agent projection and refuses to start (zero agents spent) when it exceeds the per-run budget (900, headroom under the 1,000-agent engine cap).
- **Narrow-diff downgrade**: on a scoped run touching ≤ max(3, ¼) of a fused Track-B file's methods, the whole-class unit reviews the body-free digest instead of full bodies (when the manifest carries a digest), and adversary prompts scope their reads to the changed methods plus class structure.

### Changed
- **Arbitration is hard-capped on every preset** — `arbMax` per run (deep 36, standard 24, lean 6) and a new `arbFile` per file (6/4/3), candidates sorted must-fix-first at both levels; every trimmed finding stays contested and visible. Uncapped arbitration is what ballooned a 433-projection run into the 1,000-agent cap.
- Cross-file consistency and the adoption signal moved out of the per-run pipeline into the `signals` stage, which sees the **whole changeset** — under sharding, the previous per-run cross-file agent was blind to every other shard's files. The red team's `cross_file_inconsistencies` are returned as `cross_file_signals` for an optionally later-sequenced signals run; the default schedule runs signals concurrently with the first shard, from fingerprints alone.
- The SUT-coverage map and integration-to-unit placement flags moved out of the workflow script into the skill's deterministic merge step (Phase 5) — both are manifest/result joins that need no agents. The placement rule catalog is no longer built or passed.
- The report renders the merged campaign view: adversarial per-file verdicts supersede consensus-stage ones, per-stage cost lines (`agents_spawned`, `output_tokens` per stage result), and an explicit note when the adversarial stage was skipped at the gate.
- `error-handling.md` gains the campaign stop/resume policy: a partial (breaker-halted) stage may resume via `resumeFromRunId` (clean journal up to the halt); a storm-killed or crashed stage is relaunched clean (a storm-poisoned journal re-keys the tail and replays poorly); a campaign resumes from its directory by launching only stages without a persisted result.

## [4.1.3] - 2026-06-28

### Fixed
- Integration and migration test classes no longer carry `#[Package('{package}')]`: a source-ownership annotation has no meaning on a test class (CONV-015). The attribute, its `use` import, and the `{package}` placeholder are removed from both base templates, with a note telling the generator not to copy it from the SUT even though many existing Shopware tests carry it.
- The category-A DTO error-case example sets `expectExceptionMessage()` alongside `expectException()` instead of asserting the exception type alone (CONV-009).
- The category-C event/flow templates execute a real assertion in every method instead of leaving it commented out, and the unused `ActionSequence` arrange block (with its import) is removed.
- The migration data-update and mail-template conditionals gain the `setUp` they were missing — both previously dereferenced an unassigned `Connection`, so every generated data-update / mail-template test failed before its first assertion; the data-update block also calls `parent::setUp()` so the transaction wrapper starts.
- The schema-add migration test wraps its body in `try/finally` and rolls back in the `finally`, so a failed assertion no longer leaks DDL into sibling test classes (MIGRATION-009), matching the schema-remove pattern.
- The mail-template migration test runs both `update()` calls unguarded — genuinely re-executing for the MIGRATION-001 idempotency check — and asserts observable post-state instead of `assertNull($error)`.
- The integration message-handler, dal-flow, and multi-service templates make a behavior assertion the default instead of leaving it a `// TODO` after a sole `assertNotNull`, and the multi-service lookup filters by the arranged id instead of an unfiltered `new Criteria()` that could pass on unrelated pre-existing rows.
- Corrected stale legacy rule IDs in the generation references and templates to their current equivalents: `E018` → CONV-009, `E019` → UNIT-004, `W012` → UNIT-005, `W013` → ISOLATION-004.

## [4.1.2] - 2026-06-27

### Fixed
- The cross-cutting `coverage_overlap` map no longer silently returns empty when two manifest entries spell the same SUT differently (one absolute, one relative). The workflow canonicalizes every path to its repo-relative form — anchoring on the `src/` / `tests/` root that the classification and SUT-resolution contract guarantees — once at manifest assembly and at the coverage-map join, so the absolute and relative spellings of one SUT group into a single overlap and restore the suppressed `redundant_with_unit` placement flag. The Per-File Extraction contract asks for repo-relative paths directly so the manifest and report read cleanly; a path that resolves under neither root is rejected pre-launch as genuinely unparseable.
- UNIT-001's constructor carve-out is reworded onto the real discriminator — logic in the constructor body, not the presence of a default. A default the constructor computes or enforces (`$x ?? new DateTime()`, a clamp, a normalization, an invariant check) is testable behavior; a bare parameter or property default (`= ''` / `= 0` / `= []`) with no body logic is a trivial accessor and stays flagged under UNIT-001. Corrects the 4.1.1 example, which named the trivial case and would have waved through a correct must-fix finding.
- DESIGN-007 is resolved onto the DESIGN-003 axis (consolidate similar variations into a data provider): its title, body, and "When to mention" gate are now internally consistent. The 4.1.1 gate had re-anchored it to the DESIGN-004 "shared unbranched path" axis, contradicting the rule's own name and fix. The gate keeps a precision guard (near-identical variations differing only in input/expected values, not surface structure) and escalates to DESIGN-003 (must-fix) at 3+.

### Changed
- The changed-method ripple rule becomes a narrow/keep change-impact gate (Diff-to-Method Resolution step 6). A diff touching shared code (`setUp`/`tearDown`, a private helper, a data provider, a class property) no longer unconditionally blanks the review to full-class: it narrows to the changed + added methods when the change is backward-compatible with no rule-relevant shape change (a new optional parameter with a default, an unwired new helper, an added import), and keeps `methods: []` (full-class) when the change alters a rule-relevant property an untouched method inherits (mock strategy, assertion style, fixture source, isolation, provider keys/shape). Uncertain keeps full-class — the fail-safe default, so the worst case equals the prior behavior. This is the cost lever the `branch_touched` label is not.

### Added
- Changeset adoption signal (`adoption_opportunities`) — a reusable test abstraction the changeset introduced (a `Stub*`/`Fake*` class, a builder, a shared fixture) that an untouched changeset peer could adopt, surfaced by a dedicated read-only adoption agent. Informational only (never raises status, never a must-fix on untouched code), changeset-bounded (restricted to the manifest's own files), and emitted on diff-scoped runs only — a non-diff run has no changeset boundary, so the signal is skipped. Rendered in the report's informational band.
- The result surfaces real run cost: `summary.agents_spawned` counts every spawned agent across all waves, adversaries, arbiters, the cross-file agent, and adoption (retries included — the on-disk transcript count), and `summary.output_tokens` reports this run's output tokens. Both replace the reviewer-only `reviewers` figure that understated a real run's fan-out by an order of magnitude.

## [4.1.1] - 2026-06-27

### Added
- Team-review findings carry a `method` (the test method the finding is in; `class-level` for whole-class/structural), making the method the stable locator and the `:line` a hint that drifts between review and apply time.
- Team-review findings carry a `branch_touched` flag on diff-scoped runs — whether the finding sits on a method the diff touched. Modified files stay full-class so cross-method ripple is covered, and a new manifest `changed_methods` field preserves the literal diff-touched set even when the ripple rule blanks the review scope; method names are normalized before matching so an LLM-emitted `testFoo()` cannot invert the flag.
- Team-review findings carry an `implies_src_change` flag, collected into a `Source-Change Escalations` section with a summary count, for findings whose fix needs a production (`src/`) change rather than the test alone. Informational; never raises status; any reviewer escalates.

### Changed
- The cross-file consistency agent splits the conflated `static:: vs $this->` axis into independent assertion (`static::assert*`) and expectation (`$this->expect*`) families — `$this->expect*()` is correct PHPUnit and is never reported as drift toward `static::` — and must ground a "the convention is X" claim with a repo-wide check or sample-local framing instead of asserting it from the reviewed slice.
- Report rendering shows per-finding consensus/contested status on every finding, not only high-severity ones, and no longer collapses the convention bulk into bare location lists.

### Fixed
- CONV-004 generalizes the `$this->` setup-method exception to the whole `$this->expect*()` family (incl. `expectNotToPerformAssertions()`) and states assertion and expectation styles are independent families, closing the false positive that flagged correct `$this->expect*` as a deviation from the `static::` assertion convention.
- UNIT-001 treats a constructor that establishes a non-trivial default or invariant as testable behavior, not a trivial getter; a test that is the sole coverage of such a default is not a trivial accessor.
- ISOLATION-003 skips a loader/parser reading its own bundled resource when that content is the behavior under test (the read is behavior, not a mystery guest).
- DESIGN-007 raises a data-provider-consolidation suggestion only when the tests share a source-verified unbranched code path, not from surface arrange/structure similarity.

## [4.1.0] - 2026-06-27

### Added
- Three per-run presets set the team review's cost/quality operating point — `deep` (C=1200, M=6, 3 adversary lenses, uncapped arbitration), `standard` (C=1000, M=8, 3 lenses, uncapped — the default), and `lean` (C=800, M=14, 1 lens, arbitration capped at 6) — and three model combos set the body / adversary model tiers: `sonnet-opus` (default), `haiku-opus`, and `haiku-sonnet`. Both ride in the run manifest and fail-soft to `standard` / `sonnet-opus`. The body tier drives reviewers, reconcilers, the cross-file agent, and the should-fix arbiter; the adversary tier drives impressions, the red team, and the must-fix arbiter panel. `lean` materially lowers agent count (fewer adversary lenses across both adversary waves, capped arbitration, coarser shards); the model combos lower cost at constant agent count. `SLOTS` (3 reviewers per unit) stays fixed — the 2-of-3 consensus invariant, not a knob.
- A new SKILL Phase 2 launches the committed workflow in projection-only mode (`dry_run: true` — it short-circuits before any catalog parsing or agent spawn and returns a per-preset agent-count table: `units`, `wave0_agents`, `max_structural_agents`, `chunks`), then selects the preset and model combo via `AskUserQuestion` informed by the projection. The projection reuses the real run's exact decomposition math (`projectUnits` mirrors `buildUnits`), so the estimate cannot drift from what the run builds. A dry run requires no rule catalogs. Preset/model selection moved out of Phase 0 (now scope/cost only) into this projection-informed step; the assemble / build / render phases renumbered accordingly.

### Changed
- The default whole-class digest threshold rises from C=800 to C=1000 (the new `standard` preset): more large test classes now receive a full-body whole-class review — evaluating the `class-bodies` rule track — instead of dropping to the body-free structural digest, at no change in agent count (the whole-class unit is the same reviewer trio either way). The body-free digest escape (and the "split this test class" flag) now fires only above 1000 combined lines on `standard` (1200 on `deep`, 800 on `lean`). The pre-run digest is computed at a fixed floor of 800 (the lowest preset C) so every preset's digest-track files carry one.
- Arbitration is now preset-driven: uncapped on `deep` / `standard`, capped at `arbMax` on `lean`. Must-fix findings are always arbitrated regardless of the cap, which trims only the lower-severity tail (trimmed findings stay contested). The adversary lens count and the arbiter / adversary model tiers also follow the selected preset and model combo.

## [4.0.1] - 2026-06-26

### Fixed
- Team-review launch is reliable again and surfaces its wave groups. The run no longer passes the manifest as `args` — the value has no file channel, the ~160 KB rule catalogs cannot be emitted inline, and the prior path either tripped the committed workflow's `typeof manifest !== 'object'` guard (args arrived as a JSON string) or, via a `workflow()`-nesting workaround, collapsed all seven `phase()` waves into one display group. A new committed helper `workflow/build-run-script.sh` splices the on-disk-assembled manifest into a flat top-level copy of the committed workflow — single-point substitution of `const manifest = args;`, guarded to fail loudly if that line ever changes, with a `jq empty` validity gate — and that copy is launched via the Workflow tool's `scriptPath`, so the committed orchestration runs at top level and its waves surface. Covered by `plugin-tests/test-writing/build-run-script.bats`.

### Changed
- Pre-Run Collect is parallel: Phase 1 now fans out per-file manifest extraction to one `general-purpose` / `haiku` subagent per file (line measurements, `#[CoversClass]` source resolution, cross-file fingerprint, and the `L > C` body-free digest), replacing the sequential inline pass. Each subagent fails hard on an unresolvable SUT — returning `ambiguous` with a reason rather than guessing a source size that would silently flip the track decision — and the orchestrator resolves every flag with `AskUserQuestion` before launch. Phase 2 assembles the run input on disk with `jq --rawfile`, so the rule catalogs never enter the orchestrator's context.

## [4.0.0] - 2026-06-26

### Changed
- **Breaking — team-review skills renamed.** The entry skill `phpunit-unit-test-team-reviewing` is now `phpunit-test-team-reviewing`, and the two shared sub-skills `phpunit-unit-test-reconciling` / `phpunit-unit-test-adversarial-reviewing` are now `phpunit-test-reconciling` / `phpunit-test-adversarial-reviewing`. Invocations and activation phrases that referenced the old names must be updated. The per-type reviewing skills (`phpunit-unit-test-reviewing`, `phpunit-integration-test-reviewing`, `phpunit-migration-test-reviewing`) keep their names as routing targets.
- The team reviewer is now the **single Workflow-based reviewer for unit, integration, and migration tests**, run over one mixed manifest. `test_type` (classified by file path) is the primary routing axis: per file it selects the rule catalog, the per-type reviewing sub-skill, the decomposition track, and the adversary-lens rules. It stays strictly read-only — it never mutates the tests under review.

### Added
- Integration and migration tests now flow through the team review. `phpunit-integration-test-reviewing` and `phpunit-migration-test-reviewing` gained the team-review decomposition modes — method scope, `review_unit` track filter, body-free `digest`, and inline-rules mode — mirroring the unit reviewer.
- **Cross-cutting SUT-coverage map** (`coverage_overlap` in the result): the same source class covered by more than one test file (across or within test types), computed deterministically from the manifest's resolved `source_paths` × `test_type`.
- **Integration-to-unit placement flags** (`placement_flags`): integration tests flagged as placement-suspect when their assertions reach an INTEGRATION-008 unit-shape consensus and/or they are redundant with existing unit coverage. Informational only — never raises status — and each points at the standalone `phpunit-integration-to-unit-migrating` skill, which remains the only thing that audits placement deeply and mutates files.
- `build_rule_package` gained `group` + `test_type` parameters, rendering a single non-unit catalog (integration / migration / placement) byte-identical to the matching `get_rules` selection. The CI selection-equivalence guard now covers the non-unit groups, and a new `build_rule_package.bats` (§C3) adds byte-fidelity, content-isolation, and filename-coexistence checks for the integration / migration / placement catalogs.
- The result shape gained `files[].test_type`, `summary.files_reviewed_by_type`, `coverage_overlap`, and `placement_flags`; the cross-file consistency agent is now cross-type aware (ID management, assertion style, and fixture conventions across the unit/integration boundary).

## [3.9.0] - 2026-06-25

### Added
- Tool-call arguments are now validated against the called tool's declared `inputSchema` before dispatch. Every field listed in `required` must be present, and when the schema sets `additionalProperties: false` any field outside `properties` is rejected — the call returns an `isError` result naming the missing or unknown parameters instead of running the tool. Applies to the bundled `test-rules` server; tools without a schema are left unvalidated. Added as `validate_tool_arguments` in the shared `mcpserver_core.sh`, which is now registered as a `templates/mcp-shared/` consumer and covered by the CI template-sync check.

## [3.8.18] - 2026-06-25

### Changed
- Team-review adversaries are now **per file, K=3 independent lenses** (tautology / weak-assertion / missed-coverage), replacing the `advGroups` file-group partition. Each adversary reads exactly one file in both the Wave-0 impression pass and the Wave-2 red team, so an adversary can no longer accumulate a multi-file context, overflow the window, and be dropped — taking that file's adversarial pass with it. The red team receives the full rule catalog (category scoping a single file's adversary catalog is a dead lever) and runs on **opus**.
- Arbitration is **uncapped** and sorted **must-fix-first** (the `ARB_CAP=15` slice dropped contested must-fix findings by iteration position, not severity). A contested **must-fix** is settled by **3 opus arbiters with a majority verdict**; should-fix / consider keep a single arbiter.

### Added
- `arbitration: split` verdict — when a contested must-fix's 3 arbiters reach no majority, the finding is **kept** in the body marked `split — needs human judgment` rather than silently excluded, and counted in the new `adaptation.arbiters_split` metric.
- Size-aware re-spawn for adversaries: because `agent()` does not expose the error class, a red-team adversary's **final** retry degrades its payload (compact rule index + finding-localized reads) while earlier retries stay faithful — a faithful retry recovers a transient stall, the degraded final attempt catches a deterministic overflow — converting a residual overflow into a degraded-but-present adversary.

### Fixed
- Adversary coverage is accounted **per file**: a file is covered if ≥ 1 of its K adversaries returned, and `red_team.coverage_gap` (with its `[!CAUTION]`) fires only when **all K** of a file's adversaries die — a single adversary failure no longer flags a falsely incomplete pass.

## [3.8.17] - 2026-06-25

### Fixed
- `phpunit-unit-test-team-reviewing` no longer stalls before launching the team-review workflow (redundant advisor consults, reading the committed workflow script to "confirm" the contract, front-loading later-phase references). The advisor-suppression and committed-script-only disciplines moved from the "Execution posture" preamble — read once at load, not held at the launch decision — to the Phase 3 launch step where the decision is made, and that preamble section was removed. Phase 2 now states the rule catalog is large by design and is passed inline through `args` (no file/path channel needed, not a reason to read the script or consult the advisor).

## [3.8.16] - 2026-06-25

### Added
- Team review runs a second peer-reconciliation pass on units still contested after Wave 1 (max two passes) before forming the preliminary consensus.
- The red-team adversary now receives a fuller context package — consensus findings, withdrawn findings (with their Wave-0 reporters and withdrawal reason), and each reviewer's reconciliation record.

### Changed
- Team-review reference files (`workflow-design`, `reviewer-allocation`, `consensus-and-verdicts`, `agent-guardrails`, `red-team-context`) are now adaptation guides over the committed Workflow script, which is the source of truth: each keeps its load-bearing rules plus a "what you can adapt / already handled" surface. Cross-references between reference files were removed; file pointers live in `SKILL.md`.
- Active-voice and anti-bloat cleanup across the team-review skill, its references, and the sidecar skills (`phpunit-unit-test-reviewing`, `-adversarial-reviewing`, `-reconciling`): removed leftover "(unchanged behavior)" notes and an unreachable terminal-command guardrail (the rule-file ban is preserved), and converted narration to imperative. No review-behavior change.

### Fixed
- Report output contract declares `summary.files_with_issues` and `red_team.coverage_gap`, and the adversary coverage gap is now rendered.

## [3.8.15] - 2026-06-25

### Changed
- Commit the parameterized team-review Workflow script (`workflow/team-review.workflow.mjs`); the skill now launches it via `scriptPath` with the run manifest as `args` instead of re-authoring the script each run. The script encodes the full wave shape, every cap as a constant (including the re-instated `BUDGET_FLOOR=60000` and `ARB_CAP=15`), the six adaptation points, `RESPAWN_MAX=2` re-spawn, per-unit rule scoping, the static `T=450` threshold, and per-spawn model pinning. No new review behavior.
- Rule delivery: build the full catalog once and pass it in `args`; the script selects each agent's scoped `## RULES` block in-process — byte-identical to a scoped `build_rule_package`, CI-guarded by `selection_equivalence.bats`.
- Team-review references demoted to the design spec / prompt-template source the script implements; the Phase-1 manifest now carries `test_methods` so the script can shard a full-class Track B file.

### Removed
- Deleted the stale `team-review-workflow.mjs` research artifact; no runtime file referenced it.

## [3.8.14] - 2026-06-24

### Changed
- Raise the team-review Track-B threshold `T` from 300 to 450 (combined test+source lines), so files that comfortably fit an agent's context no longer over-decompose — fewer agents, less exposure to transient `529`. The track decision stays a static line-count threshold; reference text only. `T=450` is a pending-validation seed.

## [3.8.13] - 2026-06-24

### Changed
- Reconciling output contract now requires the one-line visible acknowledgment; it previously defined only the YAML schema and silently overrode the universal guardrail (the source of the residual "no visible output" retries).
- `phpunit-unit-test-team-reviewing` trigger scoped to unit tests in `tests/unit/`, so it no longer matches integration-test review requests it cannot serve.
- `## Execution posture` narrowed to forbid meta-reviewing the skill's design while still permitting the pre-launch input-fit check (unit-vs-integration, source-path existence).

## [3.8.12] - 2026-06-24

### Changed
- `build_rule_package` renders a scoped subset (`review_unit` / `test_category` / `scoped_review`); each agent gets only its track's `## RULES`, fixing the "Prompt is too long" deaths caused by injecting the full 49-rule catalog into every agent.
- Finding-reasoning waves carry a minimal rule payload: the arbiter gets only the contested rule, the peer and defense reconcilers only the rules their findings reference, the red team the category-scoped catalog.
- Bounded re-spawn (`RESPAWN_MAX=2`) of a dead unit/agent before graceful degradation — only that unit, never the whole fleet; an un-red-teamed in-scope file now raises a coverage-gap flag in `red_team` instead of being presented as complete coverage.

## [3.8.11] - 2026-06-21

### Changed
- Switch team-review rule delivery from a file path to inline prompt text — agents were grep-paging the catalog file instead of reviewing code. The orchestrator now reads the package once and hands each agent the rendered catalog as a `## RULES` block; `agent-guardrails.md` forbids opening any rule file by any means. The `{rules_file}` path input becomes `{rules}` inline text (Supplied-Rules Mode → Inline-Rules Mode) on the three review sub-skills; the selection predicate is byte-for-byte unchanged. Standalone single-reviewer flow unaffected (`get_rules` when `{rules}` is omitted).

## [3.8.10] - 2026-06-21

### Fixed
- Harden team-review instructions against a misbehavior where the executor audited the skill instead of running it (filesystem search, diffing a stale script, re-verifying input contracts). A front-loaded `## Execution posture` section makes the orchestrator-posture rules hard directives: do not consult the advisor, do not search the filesystem for artifacts to reuse, do not re-verify the references. Agent descriptions reworded so they no longer imply a pre-existing workflow artifact; `input-resolution.md` gains a shared-code ripple rule (a change to `setUp`/`tearDown`, a helper, a provider, or a shared property scopes the file full-class).

## [3.8.9] - 2026-06-21

### Changed
- Skip Wave-1 peer reconciliation for a unit when all three of its Wave-0 stances carry zero findings — nothing to reconcile, so no reconciler agents are spawned for it. The gate is zero-findings-only (a single finding still obliges reconciliation) and is output- and concession-rate-neutral. The `adaptation` field now reports the skipped-unit count.

## [3.8.8] - 2026-06-21

### Changed
- Require team-review agents to emit one short visible line alongside their structured output, removing the "no visible output" retry where a schema-bound turn produced no text and the agent burned a full turn re-reading context. The universal guardrail flips from "structured output only" to a one-line-summary contract; the `test-reviewer` and `test-adversary` definitions drop the text-forbidding line. Standalone flow unaffected.

## [3.8.7] - 2026-06-21

### Added
- `build_rule_package` MCP tool on the bundled `test-rules` server: renders the five unit-review groups (49 rules) once at composition time to a file under `$CLAUDE_PLUGIN_DATA` and returns its path, so team-review agents read the catalog from a file instead of each fetching it via `get_rules`. Output is byte-identical to concatenating `get_rules` over the groups (golden-tested), and it fails hard on an unset `CLAUDE_PLUGIN_DATA`, a write failure, or zero rendered rules. A new optional `{rules_file}` input (Supplied-Rules Mode) on the three review sub-skills selects rules from the package; standalone flow is unchanged when it is omitted.

## [3.8.6] - 2026-06-20

### Changed
- Pin team-review agent models explicitly on every spawn instead of stating the tiers as a fact — an unpinned spawn would silently inherit the session model, and the opus roles had no agent type to source opus from.
- Retier the cross-file consistency agent from opus to sonnet: its input is a pre-extracted structural fingerprint, not raw code, so opus was over-provisioned.

### Fixed
- Correct the stale `plugin.json` team-review description ("Wave-based Agent Teams … peer-to-peer debate") to match the Workflow migration ("Workflow-based team review … shared blackboard, no agent-to-agent messaging").

## [3.8.5] - 2026-06-20

### Changed
- Consensus merge now preserves the most complete remediation per finding: a new "Remediation payload" rule takes the superset suggestion, combines genuinely distinct sub-actions, and never picks an arbitrary stance's payload. Only `suggested` content changes; the set of findings and every status is unchanged.
- The `phpunit-unit-test-writing` fix loop applies the reviewer's `suggested` fix verbatim rather than re-summarizing or narrowing it; a wrong-looking fix is applied as given and caught by the existing re-review and oscillation handling.
- Record the fix-application fidelity contract for a future team-review fix phase (`AGENTS.md`, documentation only — team review is read-only today).

## [3.8.4] - 2026-06-20

### Changed
- Rename the rule review-mode classifier from `class-scope-only: true` to `scoped-review: include | exclude`, whose name no longer collides with the neighbouring input-axis `review-unit` field. The field is required, CI-validated, and fail-hard at index time. Behavior-preserving: the `exclude` set is exactly the rules that carried `class-scope-only: true` (CONV-005, CONV-007, UNIT-002, INTEGRATION-008), so `get_rules(scoped_review=true)` returns the same set.

### Removed
- The `class-scope-only` rule frontmatter property, retired in favor of `scoped-review`.

## [3.8.3] - 2026-06-20

### Fixed
- Team review no longer overflows the 200K context window on large test files or changesets. Each agent's work unit is decomposed deterministically from line counts against fixed thresholds: a file with combined test+source ≤ `T` (300) stays one full-class unit (3 reviewers, all rules); a larger file shards its methods into groups of ≤ `M` (8) plus a whole-class set, which above `C` (800) degrades to a body-free structural-digest review that emits a "split this test class" entry. A per-file reviewer cap `U_file` (18) bounds the pathological case, and round-robin file bundling is removed (one unit per reviewer).
- The cross-file consistency agent ingests a fixed-size structural fingerprint per file instead of every file's full consensus, so its input no longer scales with finding volume; above `F_cap` (40) files it shards by pattern dimension.
- Large changesets auto-partition into sequential chunks of ≤ `G` (300) projected reviewers, with one global cross-file pass over all fingerprints. Adversaries scale as `⌈N / K_adv⌉` (`K_adv` = 6).

### Added
- Internal `review_unit` and `digest` inputs on `phpunit-unit-test-reviewing` (the `user-invocable: false` sub-skill) — the plumbing the decomposition rides on. Both default off, so existing callers and small-file reviews behave exactly as before.

## [3.8.2] - 2026-06-19

### Added
- `review-unit` rule classification field (`method` | `class-structure` | `class-bodies`) on every rule, declaring the minimal input a rule's detection algorithm needs. The `test-rules` MCP server indexes it, exposes it in each `get_rules` metadata header, and accepts a new `review_unit` filter. Required, CI-validated, and a hard error at index time on a missing or invalid value. Purely additive and behavior-preserving.

## [3.8.1] - 2026-06-19

### Fixed
- Stop the team-review skill leaking `Workflow` implementation details (authoring a "script", baking the manifest "as constants", launching "inline", recovering via "scriptPath"), which competed with the tool's own contract and made a session write the script into the project tree. The skill now treats `Workflow` as a blackbox — specifying the review design abstractly and running it via the tool. Trigger and report unchanged.

## [3.8.0] - 2026-06-19

### Changed
- Convert team review from Agent Teams to a Claude Code Workflow. The skill is now an authoring brief that resolves the input to a file manifest, authors a Workflow script, launches it via the `Workflow` tool, and renders the result; the orchestration logic (reviewer allocation, consensus merge, red-team skip, adversary-impact tagging) moves into the script as deterministic code. The `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS` flag and the `TeamCreate`/`TeamDelete`/`SendMessage` tools are gone. Live peer debate becomes structured blackboard reconciliation (each reviewer receives peers' prior-wave findings in its prompt); cross-file consistency becomes a dedicated wave; reviewer allocation is reconceived (per-file fan-out for N ≤ 6, round-robin bundling for N ≥ 7). Trigger and report unchanged.

### Added
- `phpunit-unit-test-reconciling` skill — internal `user-invocable: false` sub-skill that re-evaluates findings against incoming critique and emits a binding revised stance in `peer` or `adversary` mode.

### Removed
- `phpunit-unit-test-debating` and `phpunit-unit-test-defending` skills, merged into `phpunit-unit-test-reconciling`; `SendMessage` from the `test-reviewer` agent and the `team-reviewing/references/message-formats.md` reference.

## [3.7.2] - 2026-06-11

### Removed
- Drop the role-persona sentences from all three agents and the team-reviewing skill ("You are a test generator." etc.) — persona prompting does not improve factual correctness, and every behavior they implied is enforced explicitly elsewhere (tool lists, scope constraints, agent descriptions, output contracts). No behavior change.

## [3.7.1] - 2026-05-13

### Changed
- All 12 skill descriptions rewritten to follow https://agentskills.io/skill-creation/optimizing-descriptions. User-facing skills (`phpunit-unit-test-writing`, `phpunit-migration-test-generation`, `phpunit-integration-test-generation`, `phpunit-integration-to-unit-migrating`, `phpunit-unit-test-team-reviewing`) lead with imperative "Use this skill when..." and list explicit trigger phrases sourced from prior descriptions and README. The 7 internal-only sub-skills (all with `user-invocable: false`) now share one minimal "Do not auto-activate" line — they should only trigger when another skill or agent invokes them by name. No behavior change.

## [3.7.0] - 2026-05-13

### Added
- `MIGRATION-009` — `setUp`/`tearDown` must not mutate DB state: new `must-fix` rule detecting DDL/DML inside lifecycle hooks (including `try/catch`), while permitting connection acquisition, PHP-side ID generation, and read-only fetches. Codifies the fix applied across 19 files in shopware/shopware PR #16799.

### Changed
- `MIGRATION-005` title and scope broadened from "in setUp/tearDown" to any cleanup site (one statement per try, catch `\Throwable`); MIGRATION-009 now owns where cleanup lives.
- Migration test template (Schema-Remove): the column restore moves from `tearDown()` to `testUpdateDestructive()` wrapped in `try/finally` (DDL is not transactional in MySQL).
- `phpunit-migration-test-reviewing` overview updated to "MIGRATION-001 through MIGRATION-009".

## [3.6.0] - 2026-05-12

### Added
- Integration test ruleset (`rules/integration/`, INTEGRATION-001..008): 8 rules covering integration-base usage, real-collaborator policy, transactional cleanup, determinism, independence, fixture-skip prohibition, setup-to-assertion balance, and a placement smoke check.
- Placement ruleset (`rules/placement/`, PLACEMENT-001..008): 8 deep-reasoning prompts, loaded only by the migrating skill.
- `phpunit-integration-test-generation` skill: detects a supported pattern (controller/route, scheduled-task, message-handler, indexer, DAL-persistence flow, multi-service) and generates a Shopware-compliant integration test, returning SKIPPED with a pointer to unit generation when the SUT is unit-shape. Validates via PHPStan/PHPUnit/ECS.
- `phpunit-integration-test-reviewing` skill: reviews integration tests against the ruleset, assuming correct placement; emits the INTEGRATION-008 smoke hint when assertion shape is entirely unit-shape.
- `phpunit-integration-to-unit-migrating` skill: user-invoked audit-and-migrate workflow that walks PLACEMENT-001..008, buckets into migrate/split/keep/delete, and applies one of 6 refactoring patterns after confirmation.
- MCP `group` enum extended with `integration` and `placement`.

### Changed
- The `test-generator` agent now serves three generation skills (unit, migration, integration); the file-write restriction is enforced per-skill in the invoking SKILL.md.

## [3.5.2] - 2026-05-07

### Changed
- Marked four sub-skills as model-only via `user-invocable: false` in their SKILL.md frontmatter so they no longer surface as user-triggerable skills: `phpunit-unit-test-adversarial-reviewing`, `phpunit-unit-test-debating`, `phpunit-unit-test-defending` (all wave-internal — they require consensus context, peer SendMessage channels, or adversary challenges as inputs), and `phpunit-migration-test-reviewing` (invoked by the `test-reviewer` agent, mirroring `phpunit-unit-test-reviewing`). Migration reviewer description rewritten from user-trigger phrasing to "Invoked by the test-reviewer agent, not directly by users."

## [3.5.1] - 2026-04-19

### Changed
- Internal shellcheck cleanup in `shared/mcpserver_core.sh`. No behavior change. The `log()` function now splits `local line` from its assignment so the `local` builtin no longer masks `date`'s exit status (SC2155).

## [3.5.0] - 2026-04-16

### Added
- `DESIGN-010` — Guard Clause Isolation in Arrange: new `should-fix` rule (categories B, C, D) requiring the arrange section to satisfy all other guards so only the intended early-return path can fire.

### Changed
- `UNIT-001`: added type-narrowing guidance — `assertIsArray`/`assertInstanceOf` that narrow a PHPStan union for a later assertion are not trivially true; `assertInstanceOf` on a single non-nullable return type is.
- Category B and C templates: arrange comment reminding the generator to satisfy other guard clauses (DESIGN-010).

## [3.3.4] - 2026-04-13

### Fixed
- All SKILL.md files: bare-path references to bundled `references/` and `templates/` files across all eight skills, so progressive disclosure loads them correctly.

## [3.3.3] - 2026-04-13

### Changed
- Generation reference `category-detection.md`: drop the Template column (the mapping is owned by `phpunit-unit-test-generation/SKILL.md`; reference files cannot point at sibling bundled files).
- Generation reference `test-requirement-rules.md`: drop a vestigial `See SKILL.md Step 1` pointer (cross-references from reference files are forbidden).

## [3.3.2] - 2026-04-13

### Changed
- `UNIT-007`: correct the Shopware unit-test feature-flag lifecycle — `FeatureFlagExtension` force-activates all flags, so `skipTestIfActive()` without `#[DisabledFeatures]` silently skips the body and `skipTestIfInActive()` is dead code. `#[DisabledFeatures]` is now the sole deactivation mechanism; detection gains silently-skipped-test, dead-guard, and redundant-guard kinds.
- `UNIT-010`: fix example uses `#[DisabledFeatures(['v6.8.0.0'])]` instead of the broken `skipTestIfActive()`.
- Generation reference `deprecation-guards.md` mirrors the UNIT-007 corrections.

## [3.3.1] - 2026-04-11

### Changed
- Reviewing skill context reduction: collapse 5 identical rule-group phases into one parameterized section with a group table; replace the `list_rules` + `get_rules(ids=...)` two-step with direct `get_rules` filter mode.
- Trim redundant examples from the reviewing/migration/generation `output-format.md` files and the category-detection references.

### Removed
- `list_rules` MCP tool (its filters are covered by `get_rules`): tool definition, `lib/list.sh`, and all references.

## [3.3.0] - 2026-04-10

### Added
- Scoped review mode: the reviewing skill accepts optional method names to restrict a review to changed/added methods; pre-existing issues in untouched methods are ignored.
- `class-scope-only` rule property to exclude a rule from method-scoped reviews (applied to UNIT-002, CONV-005, CONV-007).
- `scoped_review` MCP filter on `list_rules`/`get_rules`.
- Diff-to-method resolution: team-reviewing resolves commit/branch/PR diffs to per-file method scope and threads it through all wave spawn prompts.

### Changed
- Reviewing skill marked `user-invocable: false` (always invoked through agents or orchestrators).
- Team-reviewing wave prompts include method scope for reviewers, adversaries, debaters, and defenders.
- Output format includes a `Scope` field.

## [3.2.2] - 2026-04-10

### Changed
- `UNIT-007`: recognize `Feature::silent()` and `Feature::callSilentIfInactive()` as valid guard patterns; flag misuse.
- Split generation references for progressive disclosure: extract `exception-patterns.md`, `mocking-patterns.md`, and `deprecation-guards.md` from `common-patterns.md`, referenced per phase instead of loading the full 385-line file.

## [3.2.1] - 2026-04-10

### Changed
- Replaced explicit MCP tool lists with server-level wildcards (`mcp__plugin_dev-tooling_php-tooling`, `mcp__plugin_gh-tooling_gh-tooling`) in skill and agent frontmatter `allowed-tools`/`tools`
- Removed redundant Tool Usage Policy sections from unit test and migration test generation skills (policy is enforced by the MCP tools themselves)
- Collapsed orchestrator fix loop into a single validation step (was separate ECS fix, PHPStan, PHPUnit steps)

## [3.2.0] - 2026-04-08

### Added
- `UNIT-010` — No Error Suppression on Deprecated Code: `must-fix` rule forbidding `@` on deprecated code (ineffective in Shopware's test infra — flag active throws an unsuppressible exception, flag inactive is already silenced).

### Changed
- `UNIT-007` promoted from `consider` to `must-fix` with a full detection algorithm: reads source for `@deprecated`/`triggerDeprecationOrThrow()` and verifies the correct guard (`#[DisabledFeatures]`, `skipTestIfActive`, `skipTestIfInActive`) with matching direction.

## [3.1.0] - 2026-04-06

### Added
- `phpunit-migration-test-generation` skill: detects SQL patterns (schema-add, schema-remove, data-update, config, mail-template) and generates pattern-appropriate migration tests; forks into `test-generator` via `context: fork`.
- `phpunit-migration-test-reviewing` skill: reviews migration tests against 8 migration rules (pure instruction set).
- 8 migration rules (MIGRATION-001 through MIGRATION-008): idempotency, no helper reuse, cleanup of test-created tables/data, separate try/catch with Throwable in lifecycle hooks, hardcoded SQL identifiers, assertSame over assertEquals, mandatory `testGetCreationTimestamp`.
- Source-analysis reference (`references/source-analysis.md`) and migration test template (`templates/migration-test.md`).
- `migration` added to the `group` enum for `list_rules`/`get_rules`.

### Changed
- `test-generator` agent description broadened from "unit tests" to "tests"; plugin description mentions migration support.

## [3.0.1] - 2026-04-05

### Fixed
- Phase 9 broadcast error: prohibit `SendMessage` calls before `TeamDelete` after collecting defense stances.
- Agent name collisions across waves: spawn names now include a wave suffix (`reviewer-{n}-{wave}`); output contracts keep the stable `reviewer-{n}` identity.

## [3.0.0] - 2026-04-05

### Added
- `phpunit-unit-test-debating` skill: peer-to-peer debate within an Agent Teams wave (reviewers debate via `SendMessage`, max 2 rounds, then output a final stance).
- `phpunit-unit-test-defending` skill: defense against adversary challenges with adversary-impact tracking.

### Changed
- Breaking — wave-based team orchestration: the team-reviewing skill moves from persistent cross-wave agents to fresh spawn-per-wave agents, eliminating premature phase anticipation.
- Breaking — skills are pure instruction sets: reviewing and adversarial-reviewing drop `context: fork`/`agent:` frontmatter; callers spawn agents explicitly via `Agent(agent: "test-writing:test-reviewer")`.
- Breaking — `phpunit-unit-test-writing` Phase 3 spawns the `test-reviewer` agent instead of calling the reviewing skill directly.
- `test-reviewer`/`test-adversary` generalized as execution environments (input validation moves to skills); error handling rewritten to wave-level recovery.

### Removed
- `spawn-prompt.md` and `adversary-spawn-prompt.md` (prompts assembled inline), `debate-protocol.md` (absorbed into the debating skill), and `adversary-protocol.md` (absorbed into the defending skill).

## [2.6.1] - 2026-04-04

### Fixed
- Premature defense stances in team review: reviewers fabricated adversary arguments because Phase 4 (Defense) instructions were visible in the spawn prompt from the start. Defense rules are now delivered inline in the Phase 7 `SendMessage`, so reviewers only learn about defense when it happens.

## [2.6.0] - 2026-04-04

### Added
- `phpunit-unit-test-adversarial-reviewing` skill: 6-phase red-team skill that forms independent judgment via an intuitive code scan before consensus exposure, then challenges weak findings using MCP rule evidence.
- `test-adversary` agent: read-only execution environment (`model: sonnet`), maintaining parity with `test-reviewer` for debate balance.
- Skill references `intuitive-scan-guidance.md`, `comparison-strategies.md`, and `output-format.md`.

### Changed
- Team spawning uses explicit agent types (`agent: "test-writing:test-reviewer"` / `test-adversary`) instead of `subagent_type: "general-purpose"`.
- Adversaries form impressions concurrently during reviewer Phases 3-5 (no added wall-clock).
- Rename "advocate" / "devil's advocate" to "adversary" throughout (`advocate_impact` → `adversary_impact`, etc.).

## [2.5.0] - 2026-03-30

### Added
- `UNIT-009` — No dedicated tests for abstract classes: `must-fix` rule detecting an `abstract class` in the `#[CoversClass]` target; the generator skips abstract classes alongside interfaces and traits.

## [2.4.0] - 2026-03-27

### Added
- Red team debate round (`phpunit-unit-test-team-reviewing`): after round-1 consensus, 1-2 devil's-advocate agents challenge accepted findings, resurrect premature withdrawals, and introduce new violations; original reviewers defend (round-2 defense stances become the binding consensus input). Advocates argue but do not vote; skipped when there are zero findings or round-1 debate was already substantive.
- `advocate-protocol.md` (six adversarial rules + four defense-round rules), `advocate-spawn-prompt.md`, and `red-team-context.md` (skip conditions + YAML context-package format).

### Changed
- Phase renumbering: Verdicts & Report → Phase 8, Cleanup → Phase 9; new Phases 6 (Red Team) and 7 (Defense Round) inserted.
- Phase 2 spawns advocate agents (idle until Phase 6); the reviewer spawn prompt gains Phase 4 (Defense).
- Message formats gain `advocate_challenges` and `defense_stance`; report format gains per-finding `advocate_impact`, a Red Team Impact summary, and a `red_team` output block.
- Reviewer allocation gains an advocate-count formula (1 for N≤3, 2 for N>3); error handling gains advocate and defense-round failure scenarios.

## [2.3.2] - 2026-03-27

### Fixed
- Team review input resolution: SKILL.md Phase 1 now requires `Read` of `input-resolution.md` before any git or file discovery.
- Remove cross-skill category detection from input resolution (it is the reviewing skill's responsibility), dropping the dependency on `test-categories.md`.

### Changed
- Replace markdown-link syntax with plain relative paths in SKILL.md and reference files so progressive disclosure is not blocked by path interpolation.

## [2.3.1] - 2026-03-27

### Fixed
- Team review base-branch detection no longer hardcodes `main`/`master`; it asks the user, correctly handling stacked branches.

## [2.3.0] - 2026-03-27

### Changed
- Team review supports multiple files: accepts file paths, commits, branches, PRs, and directories, resolving to a file list. A variable reviewer pool (3-5) with balanced round-robin assignment reviews each file 3× while no reviewer sees all files; per-file consensus plus a cross-file consistency section.
- Progressive disclosure: SKILL.md refactored from a 403-line monolith to a ~200-line orchestrator with 6 reference files.
- Debate protocol gains cross-file reference rules (8-10).

## [2.2.1] - 2026-03-26

### Fixed
- Team review spawn prompt: clarify phase transitions so reviewers stop resending previous-phase responses (one `SendMessage` per phase, then go idle).

## [2.2.0] - 2026-03-26

### Added
- `phpunit-unit-test-team-reviewing` skill: consensus review using Claude Code Agent Teams — three independent reviewers analyze a file, run a one-round debate, and submit final stances; the lead merges by 2-of-3 / 3-of-3 majority with dissent annotations and a contested section. Requires `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1`.
- `debate-protocol.md`: seven rules governing evidence-based inter-reviewer debate.

## [2.1.2] - 2026-02-26

### Fixed
- Align delegation-skip logic across all sources: pure delegation methods are now documented as skip-worthy in the decision tree (`test-requirement-rules.md`), the generation quick check, and `UNIT-001.md`, matching the category-b-service template.

## [2.1.1] - 2026-02-26

### Changed
- PHPUnit invocations use `result-only` output first (orchestrator fix loop and generation skill), re-running with default output only on failure. Reduces token usage on passing runs.

## [2.1.0] - 2026-02-26

### Added
- Coverage exclusion offer (Phase 2): when a source file is SKIPPED for having no testable logic, offer to add it to `phpunit.xml.dist` `<exclude>`.
- `skip_type` field distinguishing `coverage_excluded` from `no_logic`.
- Multi-file batch exclusion: collect all trivial files into one prompt.
- SKIPPED-with-exclusion report template.

### Changed
- Orchestrator Phase 1 decision table branches on `skip_type`; file-write restrictions allow user-confirmed `phpunit.xml.dist` `<exclude>` edits (Phase 2 only).

## [2.0.3] - 2026-02-26

### Removed
- `resolve_legacy` MCP tool and its infrastructure (`resolve.sh`, `LEGACY_TO_ID`/`RULE_LEGACY` arrays).
- Legacy E/W/I identifiers: `legacy` frontmatter from all 46 rule files, legacy columns from `list_rules`, and the Legacy line from `get_rules`, plus references in skills, templates, and docs.

## [2.0.2] - 2026-02-25

### Added
- Filter mode for `get_rules`: accepts `group`, `test_type`, `test_category`, `scope`, `enforce` as an alternative to ID lookup.
- Shared `_filter_rules()` helper reused by `list_rules` and `get_rules`.

## [2.0.1] - 2026-02-25

### Fixed
- Phase execution enforcement: the "Report after" directive applies to communication only — workflow phases still execute.
- NEEDS_ATTENTION now routes through the fix loop before escalating to the user.
- Mark `phpunit-unit-test-generation` `user-invocable: false`.

## [2.0.0] - 2026-02-25

### Added
- `test-rules` MCP server serving rule content via `list_rules`, `get_rules`, and `resolve_legacy`, replacing static reference-file loading.
- `rules/` directory (rules by group, auto-discovered), `shared/mcpserver_core.sh` (stdio JSON-RPC library), and `.mcp.json`.

### Changed
- Breaking — reviewing skill rewritten from a static 14-phase reference-file workflow to an MCP-driven rule-group workflow (convention → design → unit → isolation → provider), loading only rules for the detected category.
- Breaking — the three original agents replaced by two thin fork targets, `test-generator` (acceptEdits) and `test-reviewer` (read-only); skills fork via `context: fork`.
- Breaking — the fix loop moves from the `phpunit-unit-test-reviewer-fixer` agent into the orchestrator skill (inline, max 4 iterations with oscillation detection).
- Orchestrator uses the `Skill` tool for generation/review and `Edit` + MCP tools for fix-loop validation.

### Removed
- `agents/phpunit-unit-test-generator.md`, `agents/phpunit-unit-test-reviewer-fixer.md`, and `agents/phpunit-unit-test-reviewer.md` (replaced or absorbed).
- 7 reviewing reference files now served by the MCP server, plus `feature-flags.md` (moved into `rules/unit/UNIT-007.md`).

## [1.2.8] - 2026-02-24

### Added
- `W016` — single-use test property: inline the construction at the usage site.
- `W017` — `Test` prefix on a non-test helper class: use `Stub*`, `Fake*`, or a role-based name.
- `W018` — description-only data provider parameter: use `$_dataName`.

### Fixed
- Skip test generation for source files excluded from coverage by `phpunit.xml.dist` (`<directory suffix>` and `<file>` rules).
- `E018`: decoration-pattern example uses `expectExceptionObject()` instead of bare `expectException()`.
- `phpunit-conventions.md` Pattern 3 uses `$_dataName` instead of a `$description` parameter.

## [1.2.7] - 2026-02-23

### Fixed
- `E008`: state both directions explicitly — flag `static::expectException*()`, do not flag `$this->expectException*()`; narrow the Quick Reference pattern to `$this->assert*()`.

## [1.2.6] - 2026-02-21

### Added
- `W015` — data provider uses `return []` instead of `yield`/`iterable`.

### Changed
- `E019`: replace `expects($this->any())` with `expects($this->atLeastOnce())` (`any()` permits 0 invocations); flag `->with(static::callback(...))` chains lacking `->expects()`.
- `E008`: `expectException*()` setup must use `$this->`, not `static::`.
- `W007`: require verb-first provider names.

## [1.2.5] - 2026-02-20

### Fixed
- `W012`: exclude `createMock()` when `->with(static::callback(...))` argument verification is present (callbacks justify the mock).
- `E019`: branch the fix on `->with(static::callback(...))` presence — replace `expects($this->once())` with `expects($this->any())` rather than removing `expects()` (which discards argument assertions).
- `E009`: prohibit deleting the sole coverage of a code path or collapsing a data-provider test into a parameterless one.

### Added
- `W014` (`#[Package(...)]` attribute on a test class) and `I009` (duplicated inline arrange code, ≥ 5 identical construction lines).

## [1.2.4] - 2026-02-19

### Fixed
- Corrected invocation matcher methods (`once()`, `never()`, `exactly()`) to use `$this->` instead of `static::` in all code examples and skill instructions — ECS enforces this distinction (invocation matchers are instance methods, not static assertion helpers)
- Clarified E008 scope: `static::` applies to assertion methods (`assert*`, `expect*`) only; invocation matchers inside `->expects()` require `$this->`

## [1.2.3] - 2026-02-19

### Added
- `E018` (weak exception assertion — `expectException()` without a message/code/object for parameterized exceptions), `E019` (call-count over-coupling), `W012` (`createMock()` where `createStub()` suffices), `W013` (opaque hex-UUID test identifiers).

### Changed
- Category B template defaults to `createStub()`; Category E leads with `expectExceptionObject()` and uses `\Throwable` for full object matching.
- `essential-rules.md`, `common-patterns.md`, and `mocking-strategy.md` gain stub-vs-mock guidance; reviewing overview updated to 19 error codes / 13 warnings; `E005` expanded to flag call-count verification on non-side-effect methods.

## [1.2.2] - 2025-12-19

### Changed
- Final status reports as COMPLIANT / NON-COMPLIANT instead of PASS / ISSUES_FOUND; E-codes are mandatory failures, W-codes optional.

### Fixed
- The fixer attempts all E-codes (not just tool-validation errors), no longer prompts on NON-COMPLIANT, and re-invokes when fixes failed on dependencies and iterations remain.

## [1.2.1] - 2025-12-18

### Changed
- Updated MCP tool references from `php-tooling` plugin to `dev-tooling` plugin
- Documentation now references `dev-tooling` as the required dependency

## [1.2.0] - 2025-12-18

### Changed
- Breaking — split the reviewer into `phpunit-unit-test-reviewer` (read-only) and `phpunit-unit-test-reviewer-fixer` (edit-capable, internal fix loop up to 4 iterations with oscillation detection); extends the output contract with `iterations_used`, `fixes_applied`, `oscillation_detected`.

## [1.1.0] - 2025-12-17

### Changed
- Enhanced E009 (test redundancy) detection with explicit code path analysis algorithm
- Added source class reading requirement in Phase 1 for code path identification
- Added worked example showing test method merge pattern (`SubTreeExtractor`)

### Fixed
- E009 now correctly detects methods exercising same code path (discovered via real-world test generation)

## [1.0.0] - 2025-12-16

### Added
- Three-tier skill system: generation, review, and orchestration
- Generator and reviewer agents for input validation
- Test categories with category-specific templates (DTO, Service, Flow/Event, DAL, Exception)
- Error, warning, and informational codes for compliance validation
- Review loop with oscillation and stuck loop detection
- PHPStan/PHPUnit/ECS validation via php-tooling MCP integration
- Shopware testing references (stubs, feature flags, mocking strategy)

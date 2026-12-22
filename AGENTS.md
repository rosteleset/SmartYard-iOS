# Codex Project Rules

- Run `xcodebuild` yourself when build verification is appropriate, unless the user explicitly asks not to build.
- Do not build the `Teledom(OEM-version)` branch. When the same change is present in both operator branches, verify the build on the `Sesame` branch only.
- Never pass `CODE_SIGNING_ALLOWED=NO` when building SmartYard for Simulator. SmartYard targets rely on signed App Group entitlements; disabling signing can make `containerURL(forSecurityApplicationGroupIdentifier:)` return `nil` and crash the app at launch.
- Do not ask the user to run a build that Codex can run directly.
- Verify changes with static analysis and an appropriate targeted build.
- If a build fails, inspect the error and fix issues related to the current task.
- Push the `Sesame` branch only to its designated private upstream. Never push it to `PUBLIC`.
- Push the `Teledom(OEM-version)` branch only to the `PUBLIC` GitHub remote.
- Use this commit message format:

  ```text
  <type>: <short description>

  <description of the problem or short feature description>

  - <optional commit body item>
  - <optional commit body item>
  ```

- Use only these commit types:
  - `build`: build system changes
  - `ci`: CI configuration changes
  - `docs`: documentation-only changes
  - `feat`: new functionality
  - `fix`: bug fix
  - `chore`: performance improvement
  - `refactor`: code refactoring
  - `style`: formatting and indentation
  - `test`: adding tests

- In RxSwift subscriptions, prefer `subscribe(with: self) { owner, ... in ... }` over `subscribe(onNext: { [weak self] ... })` when the subscription captures `self`.
- Prefer ternary operators over `if`/`else` when the expression stays readable and the conditional is simple.
- Follow the Google Swift Style Guide by default, unless existing project conventions or SwiftLint rules require otherwise.
- When creating new files with header comments, do not write `Created by Codex`; use `Created by Александр Попов` instead.
- Use `Sesameware` as the organization in new source-file headers and copyright notices.
- Treat localization as required whenever user-facing text changes: update the corresponding key in every supported `.lproj`, keep meaning, placeholders, formatting, and paragraph breaks consistent across translations, and never update only one locale unless the user explicitly limits the scope.
- Follow the project programmatic-layout rules below.

## Device families

- Keep `TARGETED_DEVICE_FAMILY = 1` in committed Debug and Release settings and in distribution builds until iPad layouts are ready across the app.
- Use `TARGETED_DEVICE_FAMILY = 1,2` in local Debug builds for iPad development and verification. Pass `TARGETED_DEVICE_FAMILY=1,2` to `xcodebuild` to apply it to one build.

## Programmatic layout rules

- Build ordinary rows and columns with `UIStackView.vertical(...)` and `UIStackView.horizontal(...)`. Use their `spacing`, `alignment`, `paddings`, and `arrangedSubviews` parameters instead of recreating equivalent constraints.
- Add static arranged subviews with the local builder: `stackView.add { ... }`. For a dynamic array, use `stackView.add(views)`. Use `insert(at:block:)` only when insertion at a specific arranged-subview index is required.
- `UIStackView.add { ... }`, `add(_:)`, and `insert(at:block:)` return `UIView`, not `UIStackView`. When stack-specific access is needed after population, create the stack first and call `stackView.add { ... }` as a separate statement.
- Express non-uniform gaps inside stacks with `VSpacer(value)` and `HSpacer(value)`. Use `VSpacer()` or `HSpacer()` for flexible space. Do not use `setCustomSpacing` or `addArrangedSubview(_:customSpacing:)` in feature layout.
- Use `UIStackView`'s `paddings` parameter for stack layout margins. Use `addBackground(color:cornerRadius:cornerMask:)` when a stack itself needs a background.
- Pin a child to all four parent edges with `pinSubview`. Use `.init(inset: value)` when all four insets are equal; spell out `UIEdgeInsets(top:left:bottom:right:)` only when they actually differ.
- Use `view.insets(...)` or `view.add(insets:)` when a view needs to be wrapped in an inset container before it is placed in a stack.
- Add a subview with SnapKit constraints through `addSubview(view) { make in ... }`. Use direct `snp.makeConstraints` only when the view is already in the hierarchy.
- Use SnapKit mainly for fixed control/icon sizes, aspect ratios, overlays, centering, and relationships that stack layout cannot express cleanly. Do not introduce `NSLayoutConstraint.activate`, anchors, or `translatesAutoresizingMaskIntoConstraints` in new feature layout when the local DSL or SnapKit can express the layout.
- Do not hardcode the overall width or height of content views, modal content, cells, or screens. Derive container size from safe/readable guides and intrinsic content. Fixed dimensions remain acceptable for genuinely fixed controls, icons, and bounded media.
- For xibless views and cells, keep visual configuration in `setupUI` and hierarchy/layout construction in `setupConstraints`.
- Before creating custom buttons, controls, or repeated UI pieces, check for existing project components such as `SmartYardActionModeButton` and reuse them when they fit.
- In reusable cells, keep `prepareForReuse` focused on lifecycle cleanup such as resetting dispose bags and cancelling async work; do not duplicate UI state that is always set by `configure`.
- Prefer existing utilities from SwifterSwift and local extensions before adding custom helper code.

## Version-up and What's New workflow

- Treat every `v-up` as a release-preparation trigger for `What's New`.
- Work from the target operator branch. Find the latest previous `v-up` reachable from that branch, then review the exclusive commit range up to the version being prepared.
- Convert the range into user-facing pages for that specific operator. Include notable features, interface improvements, and meaningful fixes; do not impose an arbitrary small page limit.
- Give every page a localized title, message, and SF Symbol. When a feature depends on an operator-provided service, append `*` to its title and provide a localized `footnote` explaining that availability depends on the operator's support and connected services.
- Generate `What's New` content and translations for every app locale supported by the target build. Operator branches may require different pages and wording; do not copy another operator's release notes without checking its commit range and available services.
- Keep release-specific `What's New` pages, release versions, and translations as local build-preparation artifacts. Never stage, commit, or push them. Only reusable `What's New` infrastructure belongs in the repository.
- Before archiving, verify that `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` match between the containing app and every embedded app extension. Do not start the archive while any embedded extension has a different marketing version or build number.
- Before the release build, verify that the generated release version matches `MARKETING_VERSION` and that every generated page has all required translations. After the build, restore or remove the generated release-specific changes.

## Incremental SwiftUI migration

- Use the SY prefix for new shared components. Place screen views in Flows/<Feature>/Views and observable screen state in Stores; connect existing Rx ViewModels through a Store.
- Follow [SwiftUI layout practices](Docs/SwiftUIBestPractices.md). Use intrinsic sizing, native adaptive containers, shared adaptive iPhone and iPad layouts, and safe-area footers. Dynamic Type is excluded by user decision (2026-10-28). Use fixed design typography without scaling controls or illustrations with the system text setting.
- For screens being adapted to iPad, verify supported orientations and constrained windows in a local Debug build. Preserve screen state and the iPhone layout.

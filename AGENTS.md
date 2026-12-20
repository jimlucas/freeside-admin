# Freeside Admin Development Instructions

## 1. Upstream Freeside Compatibility

- Target the installed Freeside 3.93 system.
- Consult `jimlucas/Freeside` on `FREESIDE_3_BRANCH` rather than `master` for the upstream implementation.
- Preserve compatibility with the installed Freeside version.
- Before implementing or changing a display, inspect the corresponding legacy renderer and native model methods.
- Prefer existing Freeside methods, libraries, and application functionality over duplicate implementations.
- Do not assume functionality from newer Freeside versions is available in Freeside 3.93.
- If local behavior may differ from upstream, identify the difference and confirm ambiguous choices with the user.

## 2. Configuration and Employee Preferences

- Cross-reference applicable global Freeside configuration options in `FS::Conf` and individual employee preferences, including `$curuser->option(...)`.
- Honor existing settings, preferences, and defaults rather than inventing equivalent settings.
- Preserve native configuration precedence and fallback behavior.
- Do not introduce redundant configuration options or employee preferences without explicit approval.
- Record applicable configuration keys, employee preferences, and their effects in the administrator documentation.
- Test both enabled and disabled values and relevant fallback cases.

## 3. Authorization and Data Integrity

- Keep current development read-only.
- Preserve native employee authorization and agent/customer scoping.
- Do not bypass existing Freeside access controls.
- Do not expose customer, employee, billing, or other restricted information beyond the authenticated employee's authorized scope.
- Do not add write operations or change existing data or configuration without explicit approval.
- Do not execute database schema changes, migrations, or destructive SQL statements without explicit approval.
- Never include credentials, authentication tokens, or sensitive customer information in source code, documentation, test fixtures, or commit messages.

## 4. Concurrent Development

Multiple AI development instances and human developers may be working on this repository simultaneously.

- Treat each development instance as an independent contributor.
- Work only on the assigned feature branch.
- Do not create, switch, rename, or delete branches without authorization.
- Never commit directly to protected or shared integration branches without explicit authorization.
- Fetch upstream changes before beginning development.
- Verify the current branch and working tree status before modifying files.
- Never discard, overwrite, or revert changes made by another contributor without explicit approval.
- Do not modify files outside the assigned development scope without explicit authorization.
- Report potential conflicts, overlapping changes, and dependencies involving other development tasks.
- Do not assume that another development instance is aware of changes made during the current task.
- Document architectural decisions that may affect other development tasks.
- Use isolated working directories or Git worktrees whenever practical.
- Use isolated test environments and test databases when concurrent testing could interfere with other contributors.

## 5. Git and Source Control

- Preserve existing repository history.
- Never force-push.
- Never perform destructive Git operations without explicit approval.
- Keep commits focused on a single logical change or assigned development task.
- Use clear and descriptive commit messages.
- Avoid including unrelated modifications in commits.
- Do not commit temporary files, debugging output, local configuration, credentials, or generated artifacts unless intentionally required by the project.
- Review the complete Git diff before committing changes.
- Synchronize with the intended integration branch before submitting completed changes.
- Submit changes through a pull request unless otherwise instructed by the user.
- Do not approve or merge your own pull request without explicit authorization.
- Leave final integration and release authority with the repository maintainer.

## 6. Coding Standards and Architecture

- Preserve existing project architecture and coding conventions.
- Maintain compatibility with the languages, frameworks, libraries, and dependencies used by the installed application.
- Preserve compatibility with Freeside's Perl modules and HTML::Mason implementation where applicable.
- Maintain PostgreSQL compatibility.
- Preserve existing application functionality and backward compatibility unless otherwise instructed.
- Reuse existing application components, functions, and methods whenever practical.
- Avoid unnecessary dependencies.
- Avoid unrelated code refactoring.
- Do not perform broad architectural changes without explicit approval.
- Prefer maintainable, readable, and appropriately documented implementations.
- Investigate the underlying cause of a defect rather than masking its symptoms.
- Identify and document any intentional deviations from native Freeside behavior.

## 7. Database Standards

- Inspect the existing database schema and applicable Freeside model methods before implementing database queries.
- Prefer native Freeside model methods where appropriate.
- Preserve existing table relationships, constraints, and data semantics.
- Use parameterized SQL statements when applicable.
- Consider query performance and database resource utilization.
- Avoid unnecessary database queries and inefficient repetitive lookups.
- Preserve native employee authorization and agent/customer scoping in all data retrieval operations.
- Document proposed database schema modifications and their implications.
- Do not implement database schema modifications without explicit approval.
- Preserve the current read-only development requirement.

## 8. Testing and Quality Assurance

- Run applicable automated tests and validation checks before submitting changes.
- Validate syntax for all modified source files where tooling permits.
- Test modified functionality for expected behavior and regression risks.
- Test applicable configuration options and employee preferences in both enabled and disabled states.
- Test relevant default values, missing values, and fallback behavior.
- Verify employee authorization and agent/customer scoping.
- Evaluate compatibility with the installed Freeside 3.93 system.
- Identify potential interactions with changes introduced by other development tasks.
- Distinguish automated checks, static analysis, local testing, and live integration acceptance.
- Never claim that a test passed unless it was actually executed successfully.
- Explicitly report tests that could not be performed and the reasons they could not be performed.
- Do not represent automated validation as successful live integration acceptance.
- Report known defects, limitations, and unresolved concerns.

## 9. Documentation

- Maintain accurate administrator and developer documentation.
- Document applicable global Freeside configuration options.
- Document applicable employee preferences.
- Document configuration defaults, precedence, and fallback behavior.
- Document authorization and access-control requirements where applicable.
- Document new functionality and modifications to existing functionality.
- Document installation, upgrade, and dependency requirements when applicable.
- Document proposed database schema changes.
- Document intentional deviations from native Freeside behavior.
- Keep documentation synchronized with the actual implementation.
- Remove or update obsolete documentation when functionality changes.

## 10. Versioning and Release Management

- Keep release changes scoped to the assigned development objectives.
- Follow the project's established version numbering conventions.
- Update the version number and changelog for applicable release changes.
- Do not independently introduce a new version numbering convention.
- Coordinate version number changes when multiple development instances are contributing to the same release.
- Do not assume that a version number observed at the beginning of development remains available for release.
- Resolve version and changelog conflicts during integration.
- Do not independently publish or deploy releases without explicit approval.
- Distinguish development completion from release readiness and live integration acceptance.

## 11. Development Completion Reporting

At the completion of each development task, provide a concise report containing:

- Summary of implemented changes.
- Current development branch.
- List of added, modified, and removed files.
- Applicable upstream Freeside references.
- Applicable global configuration options.
- Applicable employee preferences.
- Authorization and data-access considerations.
- Automated checks and tests performed.
- Results of completed tests.
- Tests requiring live integration acceptance.
- Potential conflicts with concurrent development.
- Known limitations and unresolved issues.
- Decisions and assumptions made without explicit user guidance.
- Version and changelog changes.
- Commit identifiers and pull request references, when applicable.

## 12. Instruction Precedence and User Authorization

- Explicit user instructions take precedence over repository-level development conventions.
- Follow applicable repository instructions and any more specific instructions governing individual directories.
- Do not silently disregard conflicting requirements.
- Identify conflicting instructions and obtain clarification when necessary.
- When implementation requirements are ambiguous, prefer existing Freeside behavior and established project conventions.
- Obtain explicit approval before expanding development scope, modifying protected functionality, introducing write operations, or making irreversible changes.
- The repository maintainer retains final authority over architectural decisions, integration, releases, and production deployment.

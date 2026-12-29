# Workfreak

- `apps/ios` (SwiftUI), `apps/web` (Next.js), `server` (Node, Postgres). Each folder has its own README with run and test commands. There is no root build.
- Interface text and code comments are in Serbian, Latin script. READMEs and commit messages are in English.
- Before changing anything visible, read `docs/design-system.md`. Reuse its components, take colors from `Theme` and text styles, corners and spacing from `Style.swift`, run `python3 apps/ios/check-design.py`, and update it in the same change when a rule or a component changes.
- Never commit server addresses, signing teams or keys. The iPhone app reads them from `apps/ios/Local.xcconfig`, the server from environment variables.
- The default profile is in `Plan.Defaults` and must be made-up numbers. Setup saves the profile even when the user leaves the defaults (`Plan.keep`), and `PlanProgress.restoreProfile` does it for phones set up earlier. Height is the exception: on those phones a new default still applies.
- Keep the bundle ID and Keychain service `me.workfreak.app`. Changing either one disconnects installed apps from their data or their assistant.
- Every change goes through a pull request and merges only when its `verified` check is green. In the pull request, say what you ran and what nobody has tried yet, such as a real phone.
- When you change what the app sends to the server, or what the server accepts, run the app's real request against the server code from the same branch before merging. Unit tests on one side don't prove it.

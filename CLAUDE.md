# Workfreak

- `apps/ios` (SwiftUI), `apps/web` (Next.js), `server` (Node, Postgres). Each folder has its own README with run and test commands. There is no root build.
- Interface text and code comments are in Serbian, Latin script. READMEs and commit messages are in English.
- Never commit server addresses, signing teams or keys. The iPhone app reads them from `apps/ios/Local.xcconfig`, the server from environment variables.
- The iPhone app never saves a profile value the user leaves at its default. Changing the defaults for weight, target or weeks therefore changes existing users' plans.
- Keep the bundle ID and Keychain service `me.workfreak.app`. Changing either one disconnects installed apps from their data or their assistant.

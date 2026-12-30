# Contributing

Anyone can contribute. You can write issues and pull requests in Serbian or English.

- **Found a bug?** Open an issue with what you did, what you expected and what happened. Leave out your real health data, invite codes and keys.
- **Have an idea?** Open an issue before writing a large change, so we can agree on the direction first.
- **Changing a screen?** Read the start of the [design system](docs/design-system.md) first. It has a short list to check before you add something, and `python3 apps/ios/check-design.py` finds colors and sizes that go around the system.
- **Want to find something to fix?** Use the app as one of the [made-up users](docs/testing.md) and tell us where it got in your way.
- **Small fix?** Send the pull request straight away.
- **Found a security problem?** Do not open a public issue. [SECURITY.md](SECURITY.md) says how to report it.

## Making a change

1. Fork the repo and create a branch.
2. Work in one folder: `apps/ios`, `apps/web`, `server` or `mcp`. Its README has the run and test commands.
3. Run that folder's checks. The same ones run on your pull request. For the iPhone app, `python3 apps/ios/testlab.py test` runs the main flows in the simulator with made-up users. [docs/testing.md](docs/testing.md) explains it.
4. In the pull request, say what changed, how you checked it and what you didn't check. Add a screenshot if the change is visible.
5. Wait for the `verified` check. It is green only when every check for the files you changed has passed. If a job was canceled because GitHub had no free Mac, run it again.

## House rules

- Interface text and code comments are in Serbian, Latin script. READMEs and commit messages are in English.
- Never commit server addresses, signing teams or keys.
- Use made-up numbers in screenshots and examples.
- A change to what the assistant or an agent receives must also update the privacy policy in `apps/web/app/i18n/privacy`, in all five languages. For the assistant, raise `version` in `AssistantConsent.swift` too, so the app asks for consent again.

By contributing you agree that your work is released under the [MIT license](LICENSE).

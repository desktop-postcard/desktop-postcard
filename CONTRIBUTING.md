# Contributing to Desktop Postcard

Thanks for helping. Bug reports and ideas are welcome as issues, and GitHub Issues is also where to ask for help. Pull requests are welcome too, once we've agreed in an issue that the change fits, so nobody spends time on something that won't be merged.

## Reporting a bug

Open an issue and include:

- The Desktop Postcard version (choose About in its menu) and your macOS version.
- The source you use (Spotlight or Bing) and how many displays are connected.
- What you did, what you expected, and what happened instead.

Security problems are the exception: report them privately, as [SECURITY.md](SECURITY.md) explains.

## Suggesting an idea

Open an issue that describes the problem you ran into, not just the feature you'd like. That makes it easier to find the simplest fix.

Desktop Postcard keeps to one job: a menu bar app with a short menu that puts a nice image on your desktop every day and otherwise stays out of the way. Ideas that add many options or a window full of settings may be turned down for that reason.

## Sending a pull request

Once an issue says the change is welcome:

1. Fork the repository and make your change on a branch.
2. Build and run it with Xcode (see [Build](README.md#build)). Every pull request is also built by GitHub Actions.
3. Update the [README](README.md) when behavior changes, and add a line to [CHANGELOG.md](CHANGELOG.md) under "Unreleased" (create the section if there isn't one).
4. Keep it focused: one fix or feature per pull request, and link the issue.

A few conventions:

- **Code**: Swift and SwiftUI, macOS 15 or later. The only third-party package is Sparkle, for updates; please ask in the issue before adding another. The Xcode project is generated from `project.yml` by XcodeGen and isn't committed, so change `project.yml` rather than the project.
- **Wording in the app**: short and plain, no em dashes. A menu item gets an ellipsis (…) only when it needs another step from you, like **Choose Image…**.
- **Privacy**: commits and files must not contain personal details, such as your local paths, user name, employer or email (use your GitHub noreply address for commits).

## License

Desktop Postcard is under the [MIT license](LICENSE). By sending a pull request, you agree that your contribution is released under the same license.

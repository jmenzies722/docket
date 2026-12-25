# Docket

A to-do list for people who work with Claude Code. Your reminders, your goals and your agents' work, in one place, on your Mac and iPhone.

[![Demo: handing three tasks to agents, answering a question, watching a failed test get fixed, checking the proof, then doing it from an iPhone](docs/demo.webp)](https://jmenzies722.github.io/docket/)

**[Watch it with sound](https://jmenzies722.github.io/docket/)** (33 seconds). The tasks are made up, and a stand-in plays the agents, so they finish much faster than real ones.

- **Three things a day.** One step toward a goal, one piece of work, and one thing Claude finished for you to approve. The rest waits.
- **A small start.** Ask, and Claude gets a step ready so your part takes about ten minutes.
- **A one-minute evening.** Say what you did and log your number. A missed day costs nothing: the step comes back smaller.
- **Type it the way you'd say it.** "Call the bank tomorrow 9am" sets the reminder.
- **Hand it off.** Give a task to a Claude Code agent. It works in its own copy of your project.
- **See where it is.** Every agent shows its stage: reading, making, checking, or your turn. The Agents page lists what each one did, and any question it has for you.
- **Check it before it counts.** You see what changed and which checks Docket saw pass. Nothing is committed, pushed or posted until you approve it.
- **One week, everything in it.** Your calendar, mail that waits for an answer, goal steps, to-dos and Claude's work share one timeline. Docket suggests a free time for the loose ones.
- **Just say it.** Ask Docket anything, tell it what to change, or have it take you to the right page. Every change can be undone, and it asks before it deletes.
- **Goals that move for a reason.** They go up when the real number moves or a step is finished.

Your list is kept on your Mac, with no Docket account and no Docket server. What you give Claude goes to Claude, on your own plan.

<img src="docs/mac.jpg" width="560" alt="The Agents page on the Mac: what is waiting for you, what is being worked on, and what you kept"> <img src="docs/iphone.jpg" width="161" alt="Docket on the iPhone, with a question from an agent on top">

## What you need

- A Mac with macOS 26 and [Node](https://nodejs.org) 24 or newer
- [Claude Code](https://code.claude.com/docs), signed in
- Xcode and `xcodegen`, to build the apps
- For the iPhone app: iOS 26.1 and an Apple account in Xcode

## Start

The Mac app, which runs everything:

```bash
cd mac && ./build.sh install
```

Or only the list, in your browser at http://localhost:4400:

```bash
cd server && npm start
```

The iPhone app, with your iPhone unlocked and connected:

```bash
cd ios && ./install.sh
```

## Make it yours

Docket looks for projects in `~/Code`, `~/Projects` and `~/Developer`, and reads the Claude Code login in `~/.claude`. To change that, copy [config.example.json](server/config.example.json) to `~/Library/Application Support/Docket/config.json`, edit it and open Docket again.

| Setting | What it does |
|---|---|
| `projects` | The folders your projects are in, and which Claude login each one uses |
| `logins` | The Claude logins Docket may read. Any other is never touched |
| `login` | The login for work that isn't in a project |
| `never` | Words to keep out, such as an employer's name. A project, chat, email, issue or calendar with one is left out |

If that file is broken, Docket doesn't start, so it can't read something you meant to keep out.

## Use it from Claude

Turn on **Claude Code sessions** in Docket's Settings. Then say "put that on my list", "what's next?" or "take the next one" in any new session. This is a local MCP server, so another app that runs MCP servers on your Mac can use it too:

```json
{ "mcpServers": { "docket": { "command": "node", "args": ["/Applications/Docket.app/Contents/Resources/docket/bin/mcp"] } } }
```

It can add, list, start and finish tasks, set reminders, and read or add goals. It can't approve an agent's work.

## What's in here

| Folder | What it is |
|---|---|
| [server](server) | The list, the agents and the page. Node, with no packages to install |
| [mac](mac) | The Mac app |
| [ios](ios) | The iPhone app |

## Tests

```bash
cd server && npm test
```

The Mac and iPhone tests run in Xcode: run `xcodegen generate` in `mac` or `ios`, open the project and press Cmd+U.

## Good to know

This is early. It's been used by one person on one Mac, so expect rough edges, and please [open an issue](https://github.com/jmenzies722/docket/issues) when you hit one. Apple may ask for your own app name when you build the iPhone app: `DOCKET_BUNDLE_ID=com.yourname.docket ./install.sh`.

Docket is an independent project. It isn't made or endorsed by Anthropic.

## License

[MIT](LICENSE)

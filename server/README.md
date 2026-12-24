# Docket

One list for your reminders, your goals and the work your coding agents do. Runs on your Mac; the iPhone app shows the same list.

## Start it

Open the Mac app (`../mac`). It runs this for you. Without it:

```bash
npm start
```

Then open http://localhost:4400. It needs Node 24 or newer, and nothing to install.

## Keys

C add, Cmd+Return add and give to an agent, J and K move, G give to an agent, A approve, R send back, O open in Claude, S start in Claude yourself, E done, T tomorrow, Z undo, Cmd+K search. On Today, G, O, E and T work on the big card when nothing is selected, N skips to the next one, and H opens what Claude can take.

## Reminders

Type the time with the task: "call the bank tomorrow 9am", "pay rent every month on the 1st", "stretch every weekday 7am". It shows what it understood before you add it. Docket files each task under an area (Business, Money, Health, Home, People, Learning, Code), and you can change it. At the time, it moves to the top of Today and a notification comes with Done, In an hour and Tomorrow. If you don't answer, it asks once a day.

## Goals

Open Goals and type what you want and by when. Claude writes a plan with dated steps, and nothing starts until you approve it. You can untick steps or ask for a different plan. A goal with a number (10 customers) moves only when you enter the real number, and Docket asks for it every week. Any other goal moves when a step is finished.

## Giving a task to an agent

Press G on a task, or drag it onto the typing bar. Code needs a project. Anything else (research, a draft, a comparison) is written in its own folder for you to read, and Claude can't send, post or buy anything. For code, the agent gets its own copy, writes down what "done" means, does the work, runs your tests and comes back with proof. Then you approve it or send it back with a note.

- **What approving does:** it adds one commit to the branch you're on, or opens a pull request from the main branch on GitHub. You choose per task, and Docket remembers it per project. Nothing is committed, pushed or posted before that.
- **Deleted something?** Undo (or Z) puts it back, and **Done > Recently deleted** keeps it for 30 days. An agent's unfinished work on it isn't kept.
- **Undo:** Z takes a commit back out, as long as nothing was built on top of it and you haven't pushed it. A pull request has to be closed on GitHub.
- **Proof:** a green dot means Docket saw that command run and pass. A hollow dot means it only has the agent's word.
- **What an agent can't reach:** the rest of your home folder, your saved sign-ins, GitHub, and any website except package registries.
- **What it doesn't see:** changes you haven't committed. It starts from the last commit.
- **Starting by itself:** off. Turn on **Let Claude start its own tasks** in Settings and Claude begins the steps marked "Claude can do this" when they're due. You still approve the result.
- **Limits:** three agents at once and 30 minutes a run. Start with `DOCKET_AGENTS=5 DOCKET_MINUTES=60 npm start` to change them.
- **Building whole iPhone or Mac apps** with Xcode usually doesn't work in its copy. Swift packages, Node and most command line tests do. When it can't check something, it says so.

Runs use your Claude plan, on the login you set for that folder in `config.json`.

## Your day and your calendar

Turn on **Calendar** in the Mac app's Settings, under Your day. macOS asks first. Then tick the calendars Docket may read and choose where time blocks go. It reads what's in Apple's Calendar app, so a Google calendar works once it's added there. Anything with one of your `never` words is left out.

- **Plan it** (next to Your day) has Claude look at your day, list and goals and suggest when to do what. Untick what you don't want, or type what to change.
- **Nothing goes on your calendar until you approve it.** Docket only ever changes or removes time blocks it made. Move one in your calendar and Docket follows.
- **Due dates stay as they are.** A planned task shows its time slot until that's done or cleared.
- **If a meeting lands on your plan,** it shows up in Needs you, with a way to plan around it.
- **Plan my day every morning** is off until you turn it on. It runs once a day between 6 AM and noon while the Mac is awake.
- **Where the calendar goes:** to Claude when a plan is made, with no tools and no web. Docket doesn't save your events on disk, only the plan and the blocks you approved. Agents don't get your calendar, only the words of the task you give them. Goals only hear how full your days are.

## From the terminal

Turn on **todo in your terminal** in Settings. Then `todo fix the login bug` adds a task and `todo` shows what needs you. Name a project with `#`: `todo "#ember fix the crash"`.

## From a Claude Code session

Turn on **Claude Code sessions** in Settings. It adds Docket to each Claude login in `config.json`. In any new session, say "put that on my list", ask what's on it, have it mark a task finished, or tell it to take the next one and start working. A session can't finish a task that has an agent's work on it: that one needs you.

## Gmail

Turn on **Gmail** in Settings. Emails where someone is waiting on you become tasks, with who it's from, what they want and the deadline if they gave one. Press **Reply in Gmail** to answer. Once you've replied, Docket checks the task off by itself.

- **It can only read.** Each look is a Claude run that has two tools, search and read. Sending, labelling and deleting aren't there to be used, and Docket stops the run if anything else shows up.
- **It uses the Gmail your Claude account is connected to**, so there's no key to make. It looks once an hour between 7 AM and 10 PM while Docket is open, on your Claude plan. **Check now** looks straight away.
- **What's read:** your inbox and your sent mail from the last two weeks. Promotions, social, forums and updates are left out, and so is anything with one of your `never` words. What it reads goes to Claude, like anything you ask Claude about.
- **What's kept on this Mac:** the task, who it's from, the subject, a one-line summary and a link. Never the email itself.
- **Agents never get these tasks**, because an agent can go online and an email is someone else's words.
- **Finished or deleted ones stay gone** until that person writes again.

## Linear

Press **Connect** next to Linear in Settings and paste a personal API key. It's kept in this Mac's keychain. Issues assigned to you show up in Next. Docket changes Linear only when you press **Mark done in Linear**, and Undo puts the old status back. Hiding an issue in Docket leaves it open in Linear.

## On your iPhone

Press **Set up** next to iPhone in Settings. It gives you an address and a six digit code to type into the app (`../ios`). While it's on, devices on your Wi-Fi can reach Docket on port 4401, but only a paired iPhone gets anything back. The connection is encrypted, and the iPhone remembers this Mac's certificate and refuses any other. Connect it the first time on Wi-Fi you trust, because that's when it learns which Mac is yours. A connected iPhone can start agents and approve their work, so disconnect any you no longer use. Turn it off in the same place.

## What it reads

- Claude Code sessions from the logins in `config.json` (`~/.claude` if you have none): titles, the last reply, and whether each one is waiting for you.
- Your open pull requests, through `gh`.
- Which of your projects have no copy anywhere else.

It only changes a project when you approve an agent's work. Your tasks are in `~/Library/Application Support/Docket/docket.json` and the agents' copies in `work` next to it, only on this Mac.

Anything with one of your `never` words is left out, and a Claude app account that has ever held such a session is skipped whole. A login that isn't listed isn't read.

## If something looks off

Session files are Claude Code's own format and can change with an update. Unknown lines are skipped, so the worst case is a missing session, not a broken list.

## Tests

```bash
npm test
```

# Docket for iPhone

Your whole Docket list on your iPhone: Today, Upcoming, Goals and Done. Type "call the bank tomorrow 9am" and it sets the reminder and files it for you.

- **Tap** a row to open it. **Swipe** it to finish it, move it to later or give it to an agent.
- **Today** starts with one thing, and what you can do about it right there. Swipe the card left (or press **Skip**) for the next one, and swipe it right to finish a task of your own. Two more sit under it, and the rest waits in **Everything else**. Your own tasks and goals come before Claude Code chats.
- **Claude can take…** shows up when there's work an agent can do. Untick what you'd rather keep, and one press starts the rest. You check the work before it counts.
- **Plans are cards.** Swipe through a goal's steps or your day, and start one with an agent straight from its card. Prefer a list? There's a switch above the cards.
- **Your day** is on Today too: what's on your calendar and the time set aside for tasks. Press **Plan it** and approve or change what Claude suggests. The calendar is connected on the Mac, and only the Mac reads or writes it.
- **The bar at the bottom** holds the four pages. Tap one, or slide your finger along it to switch. + adds something. On Goals, + starts a goal.
- **Deleted something?** Press Undo, or find it under **Done > Recently deleted** for 30 days.
- **Light or dark:** Settings, Look. Auto follows the iPhone.
- **Reminders ring from the iPhone itself**, even when the Mac is asleep. Answer on the lock screen: Done, In an hour or Tomorrow. Press and hold the reminder to see them.
- **Away from the Mac**, you can still add, finish and move tasks. They wait on the phone and reach the Mac the next time both are on the same Wi-Fi.
- **Emails that need an answer** show up as tasks once Gmail is on in the Mac app. **Reply in Gmail** opens the email.
- **Agents need the Mac.** Their questions, finished work and new plans only reach the phone on the same Wi-Fi, with the Mac awake.
- **"Add to Docket"** works with Siri, Shortcuts and the Action button.

It needs iOS 26.1 or newer.

Run `./install.sh` with the iPhone unlocked, on a cable or the same Wi-Fi.

- **The first time**, trust it on the iPhone: Settings, General, VPN & Device Management, your Apple account, Trust.
- **A free Apple account signs an app for 7 days.** After that it won't open until you run `./install.sh` again. Your list stays. A paid Apple Developer account makes that a year.

In the simulator it finds the Mac by itself. On a real iPhone, open Docket's Settings on the Mac, press **Set up** next to iPhone, and type in what it shows.

`App/words.js` is the Mac's own date and sorting code, so both read "friday 3pm" the same way. Run `node words.mjs` after changing `../server/lib/when.ts` or `areas.ts`.

`project.yml` is the source for the project file. Run `xcodegen generate` after changing it.

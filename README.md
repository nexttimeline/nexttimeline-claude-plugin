# NextTimeline for Claude

Edit the video project open in [NextTimeline](https://nexttimeline.studio) by asking Claude. Claude can cut and trim clips, write and style captions, remove silences, mix audio, add titles and graphics, reframe for vertical video and check the timeline for problems. You see each edit in the app and can undo it with Ctrl+Z.

## What you need

- Windows 10 or 11
- The NextTimeline desktop app with a Pro licence
- Claude Code, or a Claude Cowork session that runs on the same PC

It does not work in ordinary Claude chats, on the web or on a phone, because the editor runs on your own computer.

## Install

In Claude Code, run these two commands one after the other:

```text
/plugin marketplace add nexttimeline/nexttimeline-claude-plugin
```

```text
/plugin install nexttimeline@nexttimeline-studio
```

Then start a new Claude Code session.

## Connect

1. Open your project in NextTimeline.
2. Go to **AI Settings > External AI apps** and turn on **Allow external AI apps (MCP)**.
3. Ask Claude something like "What is on my NextTimeline timeline?"
4. Click **Allow** when NextTimeline asks.

The switch turns off when NextTimeline closes, so turn it on again next time.

## Things to ask

- "Remove the silences and tidy the captions."
- "Make this vertical and keep my face in frame."
- "Check the timeline before I export."

Claude cannot export. It opens the Export window and you press the button.

## What this plugin runs and sends

- It runs one script, `server/relay.ps1`, with the PowerShell included in Windows. It installs and downloads nothing.
- The script reads NextTimeline's `mcp-session.json` file to get the app's local address and one-session token. It connects only to `127.0.0.1` on your PC. The token is not shown to Claude.
- Tool answers go to Claude as part of your conversation. They can include file names, caption text, transcripts and, after you agree in NextTimeline, still frames.
- Some tools use the AI provider and key you set up in NextTimeline. NextTimeline asks you before it sends audio, text or frames there.
- The plugin has no analytics and stores nothing.

## If it does not connect

- **"NextTimeline is not connected"**: open the app and turn the switch on again.
- **"The NextTimeline user declined access"**: turn the switch off and on, then try again.
- **The server does not start**: your company may block PowerShell scripts. Ask your IT team about `server/relay.ps1`.

Help: https://nexttimeline.studio

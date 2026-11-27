# vpsbackup
<img width="1030" height="779" alt="image" src="https://github.com/user-attachments/assets/5799e759-4a17-47eb-993f-7a5aa3fce6d7" />

# VPS Backup

Browse a remote folder (default `/var/www`) over SSH, pick folders/files, and `scp` them to a local timestamped directory.

> 🤖 A VPS backup tool an AI wrote and a human debugged. Teamwork!

A small Lazarus / Free Pascal GUI that logs in to a VPS over SSH, lets you browse `/var/www`, tick the folders and files you want, and copies them to your local machine with `scp`.

## Features

- Browse a remote folder over SSH (key-based login)
- Pick folders and files across multiple directories into one backup list
- Download them to a timestamped local folder, keeping the remote path structure
- Cancel button, live log, and saved connection settings

## Requirements

- Lazarus and Free Pascal (`sudo apt install lazarus fpc`)
- `openssh-client` (provides `ssh` and `scp`)
- An SSH key (or `ssh-agent`) that can log in to your VPS

## Build

1. Open Lazarus and choose **Project → New Project from File…**
2. Select `vpsbackup.lpr`
3. **Run → Build**

## Usage

1. Enter host, port, user and your SSH key, then click **Connect / List**
2. Double-click folders to navigate, select items, and click **Add selected to backup list**
3. Choose a local destination and click **Back up selection**

## Credits

This program was written by **Claude**, an AI made by [Anthropic](https://www.anthropic.com), after I asked for "a simple Lazarus app to back up my VPS."

What followed:

- 🧠 Claude wrote the code without being able to compile it. Confidence: very high. Accuracy: debatable.
- 🙈 I learned that `Name` and `Parent` are already taken in Lazarus.
- 🔑 I learned that my SSH key didn't exist and my firewall hates me.
- 🔁 Several rounds of "here's the error" followed, and it now (hopefully) works.

If it deletes your website, the AI did it. If it works, I did it.

## Disclaimer

Use at your own risk. Back up your backups.

---

*Source file header, if you'd like to include the credit in the code too:*

```pascal
{ vpsbackup - written by Claude (an AI), reviewed by a human with a
  compiler and no mercy.
  If it deletes your website, the AI did it. If it works, I did it. }
```



## Requirements

* **Local machine:** `openssh-client` (`ssh` + `scp`)
* **VPS:** Nothing extra needed
* **Permissions:** Only files readable by the SSH user can be copied (no `sudo` with `scp`)
* **Authentication:** SSH key (or `ssh-agent`). Password prompts are not supported.

## Build

1. Open **Lazarus** -> **Project** -> **New Project from File...** -> select this file.
2. Go to **Run** -> **Build** (or run `lazbuild vpsbackup.lpi` after Lazarus creates it).

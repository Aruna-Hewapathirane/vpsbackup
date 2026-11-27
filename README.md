# vpsbackup
<img width="1030" height="779" alt="image" src="https://github.com/user-attachments/assets/5799e759-4a17-47eb-993f-7a5aa3fce6d7" />

# VPS Backup

Browse a remote folder (default `/var/www`) over SSH, pick folders/files, and `scp` them to a local timestamped directory.

## Requirements

* **Local machine:** `openssh-client` (`ssh` + `scp`)
* **VPS:** Nothing extra needed
* **Permissions:** Only files readable by the SSH user can be copied (no `sudo` with `scp`)
* **Authentication:** SSH key (or `ssh-agent`). Password prompts are not supported.

## Build

1. Open **Lazarus** -> **Project** -> **New Project from File...** -> select this file.
2. Go to **Run** -> **Build** (or run `lazbuild vpsbackup.lpi` after Lazarus creates it).

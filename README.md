# Incremental Backup Manager for Restricted Windows Environments

A lightweight Windows backup utility for **closed, sensitive, isolated, or highly controlled environments** where installing backup agents, PowerShell modules, third-party tools, or additional software may be difficult, prohibited, or operationally risky.

The solution is designed to run from a standard Windows batch file (`.bat`) and relies on native Windows command-line utilities such as `robocopy`, `fc`, `copy`, `mkdir`, and, where available, the Windows built-in `tar` command for ZIP creation.

> **No PowerShell, external backup client, installer, database, cloud service, or background agent is required.**

---

## Why Use It?

This tool is particularly useful for:

- Industrial and OT environments
- Air-gapped Windows systems
- Production and manufacturing workstations
- Sensitive engineering systems
- Legacy systems with strict change-control procedures
- Regulated environments
- Systems where installing new software requires lengthy validation or approval
- Environments where security policies prohibit unapproved executables or agents

### Key Advantages

- **CMD-only operation**
- **No installation required**
- **No PowerShell**
- **No third-party tools**
- **No service or background agent**
- **No internet connection required**
- **Supports files and folders**
- **Supports UNC network paths**
- **Copies only when a change is detected**
- **Optional ZIP compression**
- **Keeps one uncompressed local comparison snapshot**
- **Creates readable logs**
- **Suitable for restricted and sensitive systems**

---

## How It Works

For every configured backup block, the script:

1. Reads the block configuration from the `CONFIG` file.
2. Detects whether the source is a **single file** or a **folder**.
3. Compares the current source against the latest local snapshot in `temp`.
4. Skips the backup if no change is detected.
5. Creates a dated backup only when a change exists.
6. Optionally creates a ZIP archive.
7. Updates the local uncompressed comparison snapshot only after a successful backup.
8. Writes status and errors to `backup.log`.

This avoids repeated copying of unchanged data.

---

## Important Design Principle

The script uses two different locations:

| Location | Purpose |
|---|---|
| Backup destination | Stores dated backups, optionally as ZIP archives |
| `temp` folder | Stores only the latest uncompressed copy for comparison |

The `temp` folder is **not a historical backup location**.

It is a local comparison baseline used to determine whether the source has changed since the last successful backup.

This design is important when compression is enabled:

- The backup destination may contain a ZIP archive.
- The `temp` folder always keeps the latest source uncompressed.
- The script does not need to extract old ZIP files to compare changes.
- A ZIP is created only if a change is detected.

---

## Folder Structure

Keep the following files in the same folder:

```text
BackupManager\
│
├── run.bat
├── CONFIG
├── backup.log
└── temp\
```

The `temp` folder is created automatically if it does not already exist.

During operation, the script creates one comparison folder for every backup block:

```text
temp\
├── Documents\
└── ImportantFiles\
```

---

## Configuration

The script reads a file named exactly:

```text
CONFIG
```

> Do not name it `CONFIG.txt`.  
> The file must be called `CONFIG` and must be located next to `run.bat`.

### Example `CONFIG`

```ini
[GLOBAL]
ROOT=\\BackupServer\BackupShare

[Documents]
SOURCE=\\ProductionServer\SharedData\Documents
DESTINATION=DocumentsBackup
PATTERN=*
COMPRESS=0

[ImportantFiles]
SOURCE=\\ProductionServer\SharedData\SndRep.uni
DESTINATION=ImportantFilesBackup
PATTERN=*
COMPRESS=1
```

---

## Global Settings

### `[GLOBAL]`

```ini
[GLOBAL]
ROOT=\\BackupServer\BackupShare
```

| Setting | Description |
|---|---|
| `ROOT` | The main backup destination root, either local or a network share |

Example:

```ini
ROOT=\\ilnhv-fs01\File_transfer
```

---

## Backup Blocks

Each block represents one backup job.

```ini
[Documents]
```

The current batch file runs these block names:

```ini
[Documents]
[ImportantFiles]
```

The names in `CONFIG` must match the block names called by `run.bat`.

### Available Settings

| Setting | Required | Description |
|---|---:|---|
| `SOURCE` | Yes | Full path to the file or folder to back up |
| `DESTINATION` | Yes | Subfolder under `ROOT` where dated backups are stored |
| `PATTERN` | No | File filter for folder backups; use `*` for all files |
| `COMPRESS` | Yes | `0` for normal copy, `1` for ZIP compression |

---

## Source Types

### Folder Source

Example:

```ini
[Documents]
SOURCE=\\ProductionServer\SharedData\Documents
DESTINATION=DocumentsBackup
PATTERN=*
COMPRESS=1
```

The script identifies the source as a folder and compares it against:

```text
temp\Documents\
```

The complete folder structure and subfolders are included.

If no difference is found, no backup is created.

If a change is found, a dated backup is created.

Example destination:

```text
\\BackupServer\BackupShare\DocumentsBackup\07-23-2026\
```

---

### Single File Source

Example:

```ini
[ImportantFiles]
SOURCE=\\ProductionServer\SharedData\SndRep.uni
DESTINATION=ImportantFilesBackup
PATTERN=*
COMPRESS=1
```

The script identifies the source as a single file and compares it against:

```text
temp\ImportantFiles\SndRep.uni
```

If the file is unchanged, no backup is created.

If the file changed, a dated backup is created.

---

## Compression Modes

### `COMPRESS=0` — Normal Copy

Use normal copy mode when you want files and folders to remain directly accessible at the backup destination.

```ini
COMPRESS=0
```

Example result:

```text
\\BackupServer\BackupShare\DocumentsBackup\07-23-2026\
```

The destination contains the original files and folders.

---

### `COMPRESS=1` — ZIP Archive

Use ZIP mode when you want changed backups stored as compressed archives.

```ini
COMPRESS=1
```

The script creates a ZIP archive only when it detects a change.

Examples:

```text
\\BackupServer\BackupShare\DocumentsBackup\07-23-2026\Documents.zip
```

```text
\\BackupServer\BackupShare\ImportantFilesBackup\07-23-2026\SndRep.uni.zip
```

The comparison copy in `temp` remains uncompressed.

---

## Change Detection

### Single Files

For individual files, the script uses binary comparison:

```text
fc /b
```

This compares the actual content of the files.

A backup is skipped only when the source and the comparison copy are identical.

---

### Folders

For folders, the script uses `robocopy` in list-only mode:

```text
robocopy SOURCE TEMP /E /L
```

The `/L` switch means:

> Compare only. Do not copy, delete, or modify files.

The folder comparison detects:

- New files
- Deleted files
- Changed files
- Different file sizes
- Different modification timestamps
- Missing subfolders
- New subfolders
- Changes inside nested folders

---

## Backup Behavior

| Situation | Result |
|---|---|
| First execution | Creates a backup and initializes the `temp` snapshot |
| No change detected | No copy, no ZIP, no new backup folder |
| File changed with `COMPRESS=0` | Copies the file to the dated backup folder |
| File changed with `COMPRESS=1` | Creates a ZIP file in the dated backup folder |
| Folder changed with `COMPRESS=0` | Copies the folder contents to the dated backup folder |
| Folder changed with `COMPRESS=1` | Creates a ZIP archive in the dated backup folder |
| Backup succeeds | Updates `temp` with the latest uncompressed source |
| Backup fails | Does not update `temp`, so the change is retried next run |
| ZIP creation fails | Does not update `temp`, so the change remains pending |

---

## Example: First and Second Run

### First Run

If there is no comparison copy yet:

```text
temp\ImportantFiles\SndRep.uni
```

The script assumes that the source needs to be backed up.

If `COMPRESS=1`, it creates:

```text
\\BackupServer\BackupShare\ImportantFilesBackup\07-23-2026\SndRep.uni.zip
```

It then stores an uncompressed comparison copy:

```text
temp\ImportantFiles\SndRep.uni
```

### Second Run Without Changes

The source is compared to:

```text
temp\ImportantFiles\SndRep.uni
```

If no change is found, the output is:

```text
INFO: No changes in file [ImportantFiles]; backup skipped.
```

No new ZIP is created.

This is the intended behavior.

---

## Logs

The script writes information to:

```text
backup.log
```

### Successful Run Example

```text
INFO: Processing [Documents]
INFO: No changes in folder [Documents]; backup skipped.

INFO: Processing [ImportantFiles]
INFO: No changes in file [ImportantFiles]; backup skipped.

OK: Completed successfully.
```

### Change Detected Example

```text
INFO: Processing [ImportantFiles]
INFO: Creating ZIP: "\\BackupServer\BackupShare\ImportantFilesBackup\07-23-2026\SndRep.uni.zip"
INFO: Updating uncompressed TEMP comparison copy.
INFO: Block [ImportantFiles] completed.
```

### Error Example

```text
ERROR: Source unavailable: [\\Server\Share\MissingFile.dat].
```

---

## Requirements

- Windows system with `cmd.exe`
- Read permissions for all configured sources
- Write permissions for the configured backup destination
- `robocopy`
- `fc`
- `copy`
- `mkdir`
- `tar.exe` when using `COMPRESS=1`
- Network access to required source and destination shares

These utilities are normally available on current Windows systems.

---

## Operational Recommendations

- Test the configuration on a non-critical source before production use.
- Use a backup destination separate from the source system.
- Protect the `temp` folder from manual modification.
- Review `backup.log` after deployment and after errors.
- Keep access permissions limited to authorized users.
- Run the script manually, from an approved scheduler, or from an authorized management tool.
- Do not delete `temp` unless you intentionally want the next run to create a fresh backup baseline.

> If `temp` is deleted, the next execution behaves like a first run and creates a new backup.

---

## Limitations

- Folder comparison uses file names, folder structure, file size, and timestamps; it does not calculate cryptographic hashes for every file.
- Single-file comparison is binary and therefore stricter.
- ZIP creation requires Windows `tar.exe`.
- The current batch file runs the blocks named `Documents` and `ImportantFiles`.
- To add additional blocks, the batch file must call each new block explicitly.

---

## Security and Change-Control Benefits

This tool is intentionally simple and transparent.

It does not:

- Install software
- Install services
- Add background agents
- Open network ports
- Use cloud services
- Require internet access
- Require PowerShell
- Require third-party backup software

The backup logic is visible in a single batch file, while backup paths and options are stored in a small text configuration file.

This makes the tool easier to review, approve, deploy, and maintain in sensitive environments with strict operational or security controls.

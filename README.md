# Installomator Dialog Script

A robust wrapper script for [Installomator](https://github.com/Installomator/Installomator) with [swiftDialog](https://github.com/swiftDialog/swiftDialog) integration, designed for deployment via Jamf Pro or Jamf School.

## Features

- **Dynamic Icon Handling**: Supports local files, remote URLs (HTTP/HTTPS), and SF Symbols
- **Progress Feedback**: Visual progress indicator via swiftDialog mini window
- **Robust Error Handling**: Comprehensive parameter validation and dependency checks
- **Automatic Cleanup**: Temporary files are cleaned up on exit (including on errors/interrupts)
- **Detailed Logging**: Timestamped logs with severity levels for troubleshooting
- **Sensible Defaults**: Optional parameters have reasonable defaults

## Requirements

| Dependency | Location | Purpose |
|------------|----------|---------|
| swiftDialog | `/usr/local/bin/dialog` | User feedback UI |
| Setup Manager | `/Applications/Utilities/Setup Manager.app` | Contains Installomator |
| Installomator | `Setup Manager.app/Contents/Resources/Installomator.sh` | App installation |

## Parameters

When deploying via Jamf Pro/School, parameters are passed as `$4` through `$11`:

| Parameter | Variable | Required | Description | Default |
|-----------|----------|----------|-------------|---------|
| `$4` | `APP_NAME` | Yes | Display name shown in dialog (e.g., "Docker") | - |
| `$5` | `APP_ICON` | Yes | Icon source (see Icon Types below) | - |
| `$6` | `DIALOG_LOG_FILE` | Yes | Path to Dialog command file | - |
| `$7` | `INSTALLOMATOR_LABEL` | Yes | Installomator app label (e.g., "docker") | - |
| `$8` | `NOTIFY` | No | Notification option | `silent` |
| `$9` | `BLOCKING_PROCESS_ACTION` | No | Action for blocking processes | `prompt_user` |
| `$10` | `INSTALL` | No | Force install option | (empty) |
| `$11` | `PROMPT_TIMEOUT` | No | Timeout for user prompts (seconds) | `300` |

### Icon Types

The script supports three types of icon sources:

#### 1. Local File Path
```
/Applications/Docker.app/Contents/Resources/AppIcon.icns
/Library/Application Support/Company/Icons/myapp.png
```

#### 2. Remote URL (HTTP/HTTPS)
```
https://example.com/icons/docker.png
https://cdn.company.com/app-icons/slack.icns
```

#### 3. SF Symbols (swiftDialog native)
```
sf=app.badge.checkmark
sf=arrow.down.circle.fill
sf=gear
```

### NOTIFY Options

| Value | Description |
|-------|-------------|
| `silent` | No notifications (default) |
| `success` | Notify only on successful install |
| `all` | Notify on all events |

### BLOCKING_PROCESS_ACTION Options

| Value | Description |
|-------|-------------|
| `ignore` | Ignore blocking processes |
| `silent_fail` | Fail silently if processes are blocking |
| `prompt_user` | Prompt user to close blocking apps (default) |
| `prompt_user_then_kill` | Prompt user, then kill if not closed |
| `kill` | Kill blocking processes immediately |

## Exit Codes

| Code | Description |
|------|-------------|
| `0` | Success |
| `1` | Parameter validation failed |
| `2` | Icon fetch/preparation failed |
| `3` | Dialog app not found |
| `4` | Setup Manager not found |
| `5` | Installomator script not found |
| `*` | Installomator exit code (passed through) |

## Jamf Pro Deployment

### 1. Upload the Script

1. Navigate to **Settings** > **Computer Management** > **Scripts**
2. Click **New**
3. Enter a display name (e.g., "Installomator with Dialog")
4. Paste the script contents
5. Configure parameter labels:

| Parameter | Label |
|-----------|-------|
| Parameter 4 | App Name |
| Parameter 5 | App Icon (path or URL) |
| Parameter 6 | Dialog Log File |
| Parameter 7 | Installomator Label |
| Parameter 8 | Notify Option |
| Parameter 9 | Blocking Process Action |
| Parameter 10 | Install Option |
| Parameter 11 | Prompt Timeout |

### 2. Create a Policy

1. Navigate to **Computers** > **Policies**
2. Click **New**
3. Configure General settings (name, trigger, frequency)
4. Add the script under **Scripts**
5. Fill in the parameter values

### Example Policy Configuration

**Installing Docker:**
- Parameter 4: `Docker`
- Parameter 5: `/Applications/Docker.app/Contents/Resources/AppIcon.icns`
- Parameter 6: `/var/tmp/dialog.log`
- Parameter 7: `docker`
- Parameter 8: `silent`
- Parameter 9: `prompt_user`
- Parameter 10: (leave empty)
- Parameter 11: `300`

**Installing Slack with Remote Icon:**
- Parameter 4: `Slack`
- Parameter 5: `https://cdn.example.com/icons/slack.png`
- Parameter 6: `/var/tmp/dialog.log`
- Parameter 7: `slack`
- Parameter 8: `success`
- Parameter 9: `prompt_user`
- Parameter 10: `force`
- Parameter 11: `300`

## Jamf School Deployment

### 1. Upload the Script

1. Navigate to **Devices** > **Scripts**
2. Click **Add Script**
3. Enter a name and paste the script contents

### 2. Create a Profile or Use in Workflow

Configure the script with the required parameters in your deployment workflow.

## Local Testing

You can test the script locally (requires all dependencies installed):

```bash
# With local icon
sudo ./installomator-dialog.sh "" "" "" "Docker" \
    "/Applications/Docker.app/Contents/Resources/AppIcon.icns" \
    "/var/tmp/dialog.log" "docker" "silent" "prompt_user" "" "300"

# With remote icon
sudo ./installomator-dialog.sh "" "" "" "Slack" \
    "https://example.com/slack-icon.png" \
    "/var/tmp/dialog.log" "slack" "silent" "prompt_user" "" "300"

# With SF Symbol
sudo ./installomator-dialog.sh "" "" "" "Zoom" \
    "sf=video.fill" \
    "/var/tmp/dialog.log" "zoom" "silent" "prompt_user" "" "300"
```

> **Note:** The first three parameters (`$1`, `$2`, `$3`) are reserved by Jamf and should be empty when testing locally.

## Troubleshooting

### View Logs

The script outputs timestamped logs to stdout. In Jamf Pro, check the policy logs for details.

### Common Issues

| Issue | Cause | Solution |
|-------|-------|----------|
| Exit code 2 | Icon download failed | Check URL is accessible, verify network connectivity |
| Exit code 3 | Dialog not installed | Install swiftDialog to `/usr/local/bin/dialog` |
| Exit code 4 | Setup Manager missing | Install Setup Manager to `/Applications/Utilities/` |
| Exit code 5 | Installomator missing | Verify Installomator.sh exists in Setup Manager |

### Debug Mode

To enable verbose Installomator output, modify the script to set `DEBUG=1` instead of `DEBUG=0`.

## Changelog

### v1.0.0
- Initial release
- Dynamic icon handling (local, URL, SF Symbol)
- Comprehensive parameter validation
- Automatic cleanup with trap handlers
- Structured logging with timestamps

## License

This script is provided as-is for use with Jamf Pro and Jamf School deployments.

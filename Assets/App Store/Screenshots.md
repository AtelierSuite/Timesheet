# Timesheet screenshots

Each device has eight scenes in English and Japanese. The mobile images fill the canvas edge to edge. The composer adds no text or device frame.

iPhone uses 1242 × 2688 pixels. To export at the original 1206 × 2622 resolution, run `./compose.swift "iPhone 6.3"`.

Run these commands from this directory. The list shows the device, shot ID and both scene names in display order. The names are for review only.

```sh
./compose.swift --list
./compose.swift --check
```

Choose a free iPhone Pro simulator with T3 device_list and device_open. Set UDID to its identifier and AGENT_DEVICE to the exact command returned by device_open. The host XCTest suite uses that session to stage the native app, wait for localized controls and capture each display at full resolution. The Debug copy has its own bundle identifier and local fixtures.

```sh
export UDID="<simulator identifier>"
export AGENT_DEVICE="<absolute path from device_open>"
DEVICE=iPhone ./capture.sh en ja
./compose.swift iPhone
./compose.swift --verify iPhone
```

Use SCREENSHOT_ROOT to direct raw captures and exports to a separate directory. Without it, Raw and the device folders here are used. Keep the same root for capture, composition and verification. Set ONLY to a comma-separated list of IDs for retakes. Use SKIP_BUILD=1 only with a current build. DERIVED_DATA must be outside the project.

The Swift verifier checks scene counts, matching IDs in both languages, distinct captures, canvas size and RGB opacity. It recomposes each export and compares the pixels. Inspect the native UI in both languages for legibility, missing content, open alerts and cropping. The older images in `Archive` are excluded.

## Shot list

### iPhone

| ID | English | 日本語 |
| --- | --- | --- |
| `01-clock` | Clock in & out | 簡単打刻 |
| `02-timesheet` | Check your time worked | 時間管理をしっかり |
| `03-tasks` | Keep track of tasks | タスク管理も簡単 |
| `04-earnings` | See your pay breakdown | 給与の内訳を確認 |
| `05-session` | Work session | 勤務の記録 |
| `06-export` | Export options | 書き出しオプション |
| `07-pay` | Pay settings | 給与の設定 |
| `08-project` | Project history | プロジェクトの履歴 |

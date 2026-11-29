# Mobile project CodeGraph handoff

Responsible role: Code intelligence.

Source HEAD: `06702b85e792233ecd31bb3302a183f78e873805`. Initial worktree clean. Current version declaration is empty and engineering baseline null; use actual Git subtree identities and raw source SHA-256 in evidence. Reviewed file_manifest.txt, project entry paths, readme.txt, prior index handoff and recent Git history. The current goal includes iOS despite historical readme scope.

AIP is a product container without a root index. Existing CodeGraph 1.6.0 CLI was used for normal incremental sync and live queries. No callable CodeGraph MCP is attached. No initialization, rebuild, installation, upgrade, product implementation or device action was performed.

Evidence: [validation JSON](../evidence/codegraph_mobile_20261129.json). Includes exact commands, UTC times, exit codes, status before/after, bounded source excerpts, response hashes and raw source hashes. No full database or whole source dump is delivered.

## Verified existing roots

### android

- projectPath: `D:\mypro\beiwo2\AIP\dengbei_care`
- indexPath: `D:\mypro\beiwo2\AIP\dengbei_care\.codegraph` (local only)
- Source subtree: `7caa53518f75d8ca8823e1909f37903090654c91`; last subtree commit: `a83861fcf4b360520c56223b09446ca9508547bd`. No source diff against HEAD.
- Coverage: Local Kotlin/Java, properties and selected XML, tests and embedded Paho. Tests/Paho deprioritized. External Android dependencies and APKs are outside coverage.
- Exact exclusions/deprioritization: `{"exclude": ["iOS开发资料/", ".idea/", ".gradle/", "build/", "app/build/"], "deprioritize": ["app/src/test/", "app/src/androidTest/", "app/src/main/java/org/eclipse/paho/"]}`
- Sync finished UTC: 2026-11-29T03:13:42.337881+00:00; status verified UTC: 2026-11-29T03:13:42.673888+00:00.
- 113 files / 3009 nodes / 6565 edges. Complete; pendingRefs=0, pendingChanges=0, worktreeMismatch=null, reindexRecommended=false. Sync exited 0, already current. No empty index.
- Evidence section: `roots[name=android]`.
- Actual explore: `app/src/main/java/com/jinyuni/dengbei_care/protocol/GatewayFrameCodec.kt`; exit 0; 151 current source lines returned; UTC 2026-11-29T03:13:43.001290+00:00. Returned lines match disk decoding; raw file SHA-256 retained.
- Actual explore: `app/src/main/java/com/jinyuni/dengbei_care/BaseActivity.kt`; exit 0; 25 current source lines returned; UTC 2026-11-29T03:13:43.347949+00:00. Returned lines match disk decoding; raw file SHA-256 retained.
- Actual explore: `stopAlarm stopVibration`; exit 0; 72 current source lines returned; UTC 2026-11-29T03:13:43.744017+00:00.

Minimal query:

```powershell
codegraph explore -p "D:\mypro\beiwo2\AIP\dengbei_care" --max-files 1 "app/src/main/java/com/jinyuni/dengbei_care/protocol/GatewayFrameCodec.kt"
```

### sensor

- projectPath: `D:\mypro\beiwo2\AIP\CW32L010_StandardPeripheralLib_V1.0.5\Examples\sensor\gpio_input_output`
- indexPath: `D:\mypro\beiwo2\AIP\CW32L010_StandardPeripheralLib_V1.0.5\Examples\sensor\gpio_input_output\.codegraph` (local only)
- Source subtree: `d0535fee6ade459755b270a803887770a781978f`; last subtree commit: `6a749d4eb3e911441e0af171262dd5b4554f389c`. No source diff against HEAD.
- Coverage: USER/, COMMON/, UM2005C/, rfconfig.h and C tests; tests deprioritized. Outside-root vendor SDK excluded. Protocol reference for the phone chain only.
- Exact exclusions/deprioritization: `{"exclude": ["MDK/RTE/", "MDK/output/", "EWARM/Debug/", "EWARM/Release/", "obj/", "build/"], "deprioritize": ["test/"]}`
- Sync finished UTC: 2026-11-29T03:13:44.590899+00:00; status verified UTC: 2026-11-29T03:13:44.933302+00:00.
- 99 files / 1257 nodes / 3496 edges. Complete; pendingRefs=0, pendingChanges=0, worktreeMismatch=null, reindexRecommended=false. Sync exited 0, already current. No empty index.
- Evidence section: `roots[name=sensor]`.
- Actual explore: `USER/src/fw_core.c`; exit 0; 126 current source lines returned; UTC 2026-11-29T03:13:45.242995+00:00. Returned lines match disk decoding; raw file SHA-256 retained.

Minimal query:

```powershell
codegraph explore -p "D:\mypro\beiwo2\AIP\CW32L010_StandardPeripheralLib_V1.0.5\Examples\sensor\gpio_input_output" --max-files 1 "USER/src/fw_core.c"
```

### gateway

- projectPath: `D:\mypro\beiwo2\AIP\CH592EVT\EVT\EXAM\BLE\beiwov2`
- indexPath: `D:\mypro\beiwo2\AIP\CH592EVT\EVT\EXAM\BLE\beiwov2\.codegraph` (local only)
- Source subtree: `22c8a193daffea87408c971a53db566633f7c6ea`; last subtree commit: `4d101ae6459f89fa7f26f0d437d1d86a8be7a369`. No source diff against HEAD.
- Coverage: APP/ and Profile/ C application and GATT. Parent HAL, precompiled libraries and unrelated SDK examples excluded. Protocol reference for the phone chain only.
- Exact exclusions/deprioritization: `{"exclude": [".settings/", ".idea/", "obj/", "Debug/", "Release/", "build/"]}`
- Sync finished UTC: 2026-11-29T03:13:46.137252+00:00; status verified UTC: 2026-11-29T03:13:46.453620+00:00.
- 34 files / 508 nodes / 1066 edges. Complete; pendingRefs=0, pendingChanges=0, worktreeMismatch=null, reindexRecommended=false. Sync exited 0, already current. No empty index.
- Evidence section: `roots[name=gateway]`.
- Actual explore: `APP/feistel_al.c`; exit 0; 145 current source lines returned; UTC 2026-11-29T03:13:46.759727+00:00. Returned lines match disk decoding; raw file SHA-256 retained.

Minimal query:

```powershell
codegraph explore -p "D:\mypro\beiwo2\AIP\CH592EVT\EVT\EXAM\BLE\beiwov2" --max-files 1 "APP/feistel_al.c"
```

## iOS discovery and uncovered scope

No native iOS project root was found locally. iOS indexing is NOT ready and no native iOS query is claimed. The bounded native-file discovery over the non-vendor workspace found no Swift, Objective-C, Package.swift or project.pbxproj files (rg exit 1, no matches; evidence ios_discovery). The Mac filesystem was not inspected; no assertion is made about remote source.

`dengbei_care/iOS开发资料/` contains historical Android reference copies and documents, not an iOS implementation. Its README identifies Android v1.7 / 2026-07-16. Exact reference inventory is retained in ios_reference_inventory. Existing Android exclusion of this duplicate reference directory was retained to avoid old duplicate symbols. No index was created for the reference package.

Direct-read handoff paths:

- `dengbei_care/iOS版功能需求文档.md`
- `dengbei_care/iOS开发所需资料清单.md`
- `dengbei_care/iOS开发资料/README.md`
- `dengbei_care/app/src/main/AndroidManifest.xml`
- `dengbei_care/app/src/main/res/layout/activity_main.xml`
- `dengbei_care/app/src/main/res/layout/fragment_home.xml`
- `dengbei_care/app/src/main/res/layout/fragment_notifications.xml`

The layout XML files have limited graph coverage; read exact paths when needed. Hardware materials, documents, archives and unrelated SDK trees were excluded from indexing. Backend implementation source was not supplied; no server index coverage claimed. Unverified root: native iOS root is absent/unlocated, not marked queryable. When that project exists, confirm its actual root, source version, supported language and excludes, then init/sync that authorized root and demonstrate an actual current-source explore query. READY here applies only to the three existing roots above, not to iOS implementation or either phone acceptance.

## Consumer usage and refresh

Always specify the exact projectPath. Explore returns current source and static call context. Android queries locate frame decoding and alarm cancellation; semantic stopAlarm/stopVibration query includes static call context. Sensor fw_core.c and gateway feistel_al.c are protocol reference entry points. Static relationships do not establish hardware behavior, successful alarm cancellation or defect repair. Macros, runtime dispatch and external libraries remain limitations.

```powershell
codegraph sync "<projectPath>"
codegraph status --json "<projectPath>"
codegraph explore -p "<projectPath>" --max-files 1 "<symbol or exact relative file path>"
```

After source, version or ignore changes, sync, inspect status and repeat a current-source query. Do not reuse stale handoff results. No-op sync preserves old lastIndexed timestamps, so live-query evidence is required. Gateway legacy source contains non-UTF8 bytes; original raw SHA-256 is preserved and UTF8 replacement decoding matches the tool source lines. Source encoding was not modified.

The optional scripts/check_file_manifest.py is absent; bounded manifest-path existence validation found no missing paths. New output paths were read back. Evidence handoff_validation records checks. Local existence does not prove Git commit, publication or archive inclusion. Runtime owns the handoff commit and publication.

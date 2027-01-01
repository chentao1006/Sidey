Run on macOS with Xcode command line tools:

```sh
bash Tests/run-prompt-storage-tests.sh
```

The executable compiles the production persistence, reconciliation, cloud file
transport, and observable store. Only unrelated app services are stubbed. It uses
synthetic documents, isolated preferences, and temporary directories; no real
Sidey data or iCloud account is modified. File coordination requires the normal
macOS file coordination service (a restricted agent sandbox can block it).

Coverage includes local/legacy recovery, durable offline edits, interrupted
writes, unexpected versus intentional empty lists, automatic cloud repair and
initialization, three-way field merges, stable preservation of divergent edits,
late cloud completions, failed backups/saves, and retry/cancellation behavior.
Real iCloud eviction/metadata delivery is handled by download requests, metadata
inventory, and periodic retries; it is not emulated by these filesystem tests.


## Usage analytics

```sh
bash Tests/run-analytics-tests.sh
```

This compiles the production event catalog and analytics wrapper with an
in-memory SDK/preferences double. It checks the closed event catalog, legacy
wire names, no unrestricted SDK calls, opt-in and revocation, main-thread
delivery, batched flushing, and the documented daily heartbeat. Neither the
production endpoint nor the user's preferences are accessed.

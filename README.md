# zed-devcontainer-test

Minimal vanilla devcontainer — a single Alpine image, no compose. Used as a
smoke-test fixture when reporting or investigating Zed dev-container bugs
(started with Zed's `--dev-container` flag, later reused for other issues
that need "any working devcontainer".)

`.devcontainer/devcontainer.json`:

```json
{
  "name": "Minimal Test",
  "image": "alpine:latest"
}
```

## Using

With a Zed build that supports `--dev-container`:

```sh
zed --dev-container /path/to/this/fixture
```

Zed builds/pulls `alpine:latest`, creates a container, attaches a remote
session. Useful for verifying that the dev-container startup flow works
at all before investigating more involved fixtures.

## `stress-test.sh`

Loops `zed --dev-container $PWD` N times, parsing `~/Library/Logs/Zed/Zed.log`
for success (`SshRemoteClient connected!`) or failure, and cleans up docker
state between iterations. Handy when chasing flaky startup bugs.

```sh
./stress-test.sh 100            # run 100 iterations, default zed on PATH
ZED=/path/to/zed ./stress-test.sh 20
```

## Companion fixtures

- `zed-devcontainer-compose-test` — `dockerComposeFile`-based fixture that
  reproduces the duplicate-container state described in
  [zed-industries/zed#54068](https://github.com/zed-industries/zed/pull/54068).
- `zed-devcontainer-db-share-repro` — two-worktree fixture that demonstrates
  the silent db/volume reuse consequence of the compose-project-name
  divergence.

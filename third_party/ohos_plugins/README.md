# third_party/ohos_plugins

鸿蒙端 `file_selector` / `path_provider` 的 Flutter-OH 适配包，从
`https://gitcode.com/CPF-Flutter/flutter_packages.git` 精简 vendored（仅保留
`lib/`、`ohos/`、`pubspec.yaml`、`LICENSE`、README、CHANGELOG、AUTHORS，去掉 example/test）。

| 目录 | 上游分支 | 上游 commit |
|------|----------|-------------|
| `file_selector`、`file_selector_ohos` | `br_file_selector-v1.1.0_ohos` | `05111855c6772411f39d10aac43c8a276251c1d3` |
| `path_provider`、`path_provider_ohos` | `br_path_provider-v2.1.5_ohos` | `d4e49daa0acbd0bc419d58b1da27d64d44fab54b` |

本地改动（仅此两处）：把 app-facing 包 `pubspec.yaml` 中对 `*_ohos` 的 `git:` 依赖
改为同目录 `path:`，避免 `pub` 为每个 git 依赖克隆整个 `flutter_packages` 仓库。

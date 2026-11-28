# Docker Linux x64 開発・検証環境（PHP 8.5.12 ZTS オラクル同梱）

Windows 11 ホスト上のリポジトリを `/workspace` としてマウントし、Linux x64 実機環境でのビルド・`linux_preflight.py`・`all_runner` PHPT テスト・PHP 8.5.12 Linux オラクル照合・外部サービス連携試験（Phase 4/6）を実施します。

## ベース構成
- ベースイメージ: `php:8.5.12-zts-bookworm`（Debian 12 x86_64 / PHP 8.5.12 ZTS）
- 導入済みツール: `rustc` / `cargo`（stable）、`pwsh`（PowerShell 7）、`python3`、`gcc` / `g++` / `cmake` / `pkg-config`、主要開発ライブラリ（OpenSSL / SQLite3 / libxml2 / ICU / zlib / cURL / oniguruma）
- `CARGO_TARGET_DIR=/tmp/all-target`（名前付きボリューム）を使用し、Windows 側の `native/all-engine/target/` と混在させません。

## 基本コマンド
```powershell
# 1. イメージビルド
docker compose -f tools/docker/docker-compose.test.yml build linux-dev

# 2. 環境・ツール確認
docker compose -f tools/docker/docker-compose.test.yml run --rm linux-dev

# 3. Linux preflight + Linux 版 Rust ビルド + PHPT 実行例
docker compose -f tools/docker/docker-compose.test.yml run --rm linux-dev bash -lc "python3 tools/linux/linux_preflight.py --output /tmp/linux_preflight.json && cargo build --release --manifest-path native/all-engine/Cargo.toml --target-dir /tmp/all-target && /tmp/all-target/release/all_runner run-phpt oracle/php-8.5.12-tests/Zend/tests/attributes --adapter package/ALL_PHP_v3_12_adapter.ps1 --workers 4 --timeout 180 --report /tmp/linux_attr.json"
```

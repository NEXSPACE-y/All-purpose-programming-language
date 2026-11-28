# ALL (ALMIGHTY) — All-purpose programming language

ALL は、最終的にあらゆる既存プログラミング言語との互換を目指す独立した汎用言語処理系です。
現在は Windows PowerShell 5.1 上の独自処理系と、PHP 互換アダプタを開発しています。

**状態：開発中。PHP 完全互換は未達・未認定です。**

## 構成

| パス | 内容 |
|---|---|
| `package/` | 処理系・アダプタ・テスト一式（取り込み基準：v3.12.1。作業ブランチには後続改修を含む） |
| `docs/` | 仕様書 |
| `docs/provenance/` | 基準版の出どころを示すハッシュ記録と検証ログ |
| `reports/` | 入力ハッシュ・実行ログ・差分結果。過去の測定条件と新しい厳密比較を区別する |
| `tools/` | 公式PHPとの比較、要件管理、ABI・Linux環境の調査・検証ツール |

## 基準版（ベースライン）

- 元パッケージ：`ALL_PHP_v3_12_1_property_hooks_fix_20261104.zip`
- SHA-256：`219e225f86fc3c4a00d44e3c4fa4c93b62835e257f4584327e4c1b17dfe6e0d1`
- `main` の取り込みコミット `b281656` は上記ZIPの無改変展開です。後続のローカル開発ブランチの `package/` には改修があるため、正本と検証結果はブランチ・コミット・入力ハッシュで識別します。
- 2026-11-10、Windows PowerShell 5.1 で事前検査と PHP 回帰 716/716 PASS を確認しました
  （`docs/provenance/v3_12_1_validate_ps51_20261110.log`）。
  これは既存テスト集合の合格であり、PHP 完全互換を示すものではありません。

## 検証（インストールせずに実行）

以下は取り込み基準版の検証入口です。作業ブランチの検証済み候補については次節を参照してください。

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\package\ALL_PHP_v3_12_1_validate.ps1 -CompileCSharp
```

## 2026-11-12の検証済み候補 v3.17

ローカル `work/php-core-compat` のv3.16（`9d81717`）を基準に、分離作業ブランチ `codex/php-8.5.12-full-compat-20261112` で改修しています。導入済み `C:\Users\rinpa\ALL` と `main` への反映はしていません。

- 名前空間の関数・定数を実行時に解決し、同一参照位置の解決を保持。不在の関数名は固定しない。
- 未定義の関数・first-class callableの解決時点、および内部例外クラスの連続実行時の分離を修正。
- Windows PowerShell 5.1で既存940件を維持し、追加25件と合わせ **965/965 PASS**。
- 追加25例は別プロセスの公式PHP8.5.12とstdout/stderrバイト列・終了コードが一致。
- 初回14プローブは **6/14一致・8差分** が残る。965件合格を完全互換と扱わない。

[最終検証の入力ハッシュとログ](reports/v3_17-validation-20261112-final/README.md)、[連続実行の分離試験](reports/prelude-isolation-20261112-after/README.md)。

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\package\ALL_PHP_v3_17_validate.ps1 -CompileCSharp
```

## 2026-11-12の検証済み候補 v3.18

明示的なCLI実行contextを追加し、対応する診断をstderrへ、終了値を呼出し元へ渡す経路を実装しました。exit/die、isset/emptyのoffset評価、対応する構文エラーの診断も修正しています。

- 実packageで **965/965 PASS**。既存940件の定義と期待値は変更していません。
- 別プロセスの公式PHP8.5.12と、選定したCLI14例・exit23例のstdout/stderrバイト列と実終了値が一致。
- 構文98本・SHA212件・C#2件を確認し、package213ファイルの実行前後ハッシュが一致。

[実packageでの検証記録](reports/v3_18-validation-20261112/README.md)。これらは選定した回帰の結果で、PHP全体・CLI全体の完全互換は未達です。

公式PHPの[API参照台帳](reports/php-api-inventory-20261112/README.md)は、観測した13,934件をすべて未検証として記録しています。[base関数の登録照会](reports/php-registration-probe-20261112/run-01/README.md)では参照925件に対し候補は80件true・845件falseでした。登録照会の件数は、関数本体の実装完了数や互換率ではありません。

## 2026-11-12の統合チェックポイント v3.19

独立native ABIを実PHP評価器へ接続し、内部Throwable整形の乗っ取り、import alias重複、登録済み公開関数との再宣言衝突を修正しました。

- 実packageで既存 **965/965 PASS**、CLI追加37例・import23例・登録衝突等19例が一致。
- 選定したnative23例は全再測定で一致。初回の1タイムアウトも保持しています。
- private14例は **12一致・2差分**。未定義dynamic関数のError分類差を残件として記録しています。
- package216ファイルのハッシュは実行前後・strict比較後も一致。導入済みALLの45ファイルも不変です。

[統合検証・残件](reports/v3_19-validation-20261112/INTEGRATION_REVIEW.md)。PHP全体・native拡張全体・Web/Linuxは未完成で、第2段階も未着手です。

## 2026-11-28 Phase 0 基盤整備・最新到達点

2026-11-28 付の所有者決裁（[COMPAT_TARGET.md](docs/COMPAT_TARGET.md) 第 2.1 節）に基づき、2 段階マイルストーン完了定義・ハイブリッド段階移行（PS モジュール分割＋Rust VM 主系化）・Google Colab 並列検証・Docker Linux x64 検証基盤を整備しました。

### 主な整備・実測結果（2026-11-28 実測）
- **`Zend/tests/attributes` 全件 100% 合格（Windows 11 x64 ＆ Docker Linux x64 両実機）**：
  - Windows 11 x64（HP ProBook 635 Aero G7 / Ryzen 5 4500U / RAM 32 GB）：`pass=196, fail=0, skipif=8, unsupported=0`（100.0%）
  - Docker Linux x64（`all-linux-dev:php8512` / Debian 12 Bookworm / `php:8.5.12-zts-bookworm` ベース）：`pass=196, fail=0, skipif=8, unsupported=0`（100.0%、`linux_preflight.py` ＆ Linux 版 `cargo test` 全合格確認済み）
- **既存回帰・追加コア領域の合格（2026-11-28 実測）**：
  - `tests/classes`：`283/283 PASS`（既存失敗 2 件 `constants_visibility_004.phpt`, `destructor_and_globals.phpt` を解消済み）
  - `Zend/tests/constants`：`93/93 PASS`（`skipif=2`）、`Zend/tests/gc`：`73/73 PASS`（`skipif=3`）、`Zend/tests/objects`：`33/33 PASS`
- **並列 PHPT ランナー拡張（[all_runner.rs](native/all-engine/src/bin/all_runner.rs)）**：
  - `--shard <K>/<N>`（分散並列実行）および `--engine <hybrid|rust|ps>`（ハイブリッド / Rust VM 単体 / PS 単体の検証切替）と OS 非依存アダプタ解決を追加。
- **Docker / Google Colab 検証入口**：
  - Docker Linux x64 環境：[tools/docker/README.md](tools/docker/README.md)（`tools/docker/docker-compose.test.yml`）
  - Google Colab シャーディング検証ハーネス：`tools/colab/pack_for_colab.py`、`tools/colab/run_phpt_colab.py`、`tools/colab/merge_reports.py`、`tools/colab/all_phpt_runner.ipynb`

```powershell
# ローカル 並列 PHPT 検証例
& '.\native\all-engine\target\release\all_runner.exe' run-phpt '.\oracle\php-8.5.12-tests\Zend\tests\attributes' --adapter '.\package\ALL_PHP_v3_12_adapter.ps1' --workers 4 --timeout 180

# Docker Linux x64 実機ビルド＆PHPT 検証例
docker compose -f .\tools\docker\docker-compose.test.yml run --rm linux-dev
```

## 2026-11-28 Phase 1 モジュール分割・Rust 共通コア＆拡張基盤整備

- **PowerShell アダプタ責務別分割（[ALL_PHP_v3_12_adapter.ps1](package/ALL_PHP_v3_12_adapter.ps1) ＋ `package/php_adapter/`）**：
  - 42,516 行の単一ファイルを PowerShell 公式 AST 境界に基づき `01_runtime_types.ps1` 〜 `10_evaluator_and_main.ps1` の 10 モジュールへ分割し、エントリーローダー（キャッシュ付きドットソース実行）へ再構成しました。
  - `tools/Update-PackageManifest.ps1` で 232 ファイルを登録し、`package/ALL_preflight.ps1 -CompileCSharp`（PS 5.1 構文 113 本 / SHA-256 232 件 / C# 2 件）および PS 7.x 構文検査（11 本エラー 0 件）を通過しました。
- **Rust 共通コア層 ＆ 拡張レジストリ基盤（[native/all-engine/src/core/mod.rs](native/all-engine/src/core/mod.rs)・[native/all-engine/src/ext/mod.rs](native/all-engine/src/ext/mod.rs)）**：
  - 将来の他言語でも共用可能な `core::memory` / `DiagnosticLevel` と、プラグイン式拡張レジストリ（`PhpExtension` トレイト / `ExtensionRegistry` + 第 1 号 `UriExtension`）を新設し、Windows / Docker Linux 双方の `cargo test`（lib 12 件 + `all_runner` 1 件）全合格とリリースビルド成功を確認しました。
- **ゼロリグレッション ＆ Rust 単体ベースライン（2026-11-28 実測）**：
  - 分割後 PHPT 9 スイート（Windows 11 x64 `--workers 4`）：`tests/classes` **283/283**, `Zend/tests/attributes` **196/196**, `enum` **143/143**, `property_hooks` **209/209**, `closures` **135/135**, `magic_methods` **155/155**, `namespaces` **113/113**, `generators` **186/186**, `fibers` **111/111**（計 **1,531/1,531 実行可能テスト 100.00%, `fail=0, unsupported=0`**）。
  - Docker Linux x64（分割後）：`Zend/tests/attributes` **196/196 PASS (`fail=0, skipif=8, unsupported=0`)**。
  - `--engine rust` 単体ベースライン：`tests/lang` 57/283 (`20.14%`), `tests/classes` 1/283 (`0.35%`), `Zend/tests/constants` 2/93 (`2.15%`), `Zend/tests/attributes` 0/196 (`0.00%`)（全件 `fail=0`、未対応は安全に PS フォールバック）。
  - 既存レガシー `.ps1` スイート（PHP 8.4 以前基準の `ALL_PHP_v3_12_test.ps1` 709/716・`v3.16` 932/940）は分割前のベースコミット `b07bfba` 時点から存在する PHP 8.5 厳密化差分（7〜8 件）のみであることを照合確認済み。

## 完了条件と開発順序

[所有者の対象決定](docs/COMPAT_TARGET.md)はPHP8.5.12、Windows11x64/Linuxx64、CLI・内蔵Web・CGI/FastCGI・Apache・LinuxFPM、標準拡張と既存ネイティブ拡張バイナリを含みます。
第1段階はPHP完全互換、第2段階はALL自身のPHP相当の機能力と双方向呼出し・共有データです。第2段階の実装は第1段階の完了後に行います。

[要件表](docs/PHP_REQUIREMENTS_MATRIX.json)は初回棚卸しで **exhaustive=false / NOT_COMPLETE**。未分解の領域が残り、管理行数を互換率にしません。**PHP完全互換・ALLのPHP完全対応はいずれも未完了**です。

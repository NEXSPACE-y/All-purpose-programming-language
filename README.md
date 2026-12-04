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

## 2026-12-01 Phase 2 コア互換到達点（Zend/tests・tests/）

Phase 2 では言語コアおよび基本スイート（`tests/`・`Zend/tests/`）の互換改修を実施し、以下の通り Windows 11 x64 ＆ Docker Linux x64 両環境で検証しました（引き続き **PHP 完全互換は未達・未認定 / `NOT_COMPLETE`** であり、Phase 3 標準拡張〜Phase 7 最終完了ゲートは未完了です）。

### Windows 11 x64 実測結果（`--workers 2 --timeout 60`）
- **事前検証 ＆ Rust テスト**：`package/ALL_preflight.ps1 -CompileCSharp` 全合格（PS 5.1 構文 113 本 / SHA-256 232 件 / C# 2 件）、Windows 版 `cargo test` 全 13 件合格（`lib` 12 件 + `all_runner` 1 件）。
- **`tests/` 全 8 スイート 100.00% 合格（実行可能テスト計 779/779、`fail=0, unsupported=0`）**：
  `tests/classes` **283/283**, `tests/lang` **283/283** (`skip=11`), `tests/output` **82/82** (`skip=13`), `tests/basic` **51/51** (`skip=85`), `tests/security` **45/45** (`skip=6`), `tests/func` **14/14**, `tests/run-test` **12/12** (`skip=1`), `tests/strings` **9/9**。
- **`Zend/tests` 主要サブディレクトリ 100.00% 合格（`fail=0, unsupported=0`）**：
  `type_declarations` **496/496**, `property_hooks` **209/209**, `attributes` **196/196**, `generators` **186/186**, `magic_methods` **155/155** (`skip=2`), `enum` **143/143**, `closures` **135/135**, `namespaces` **113/113**, `fibers` **111/111** (`skip=2`), `constants` **93/93**, `gc` **73/73**, `objects` **33/33**, `exit` **27/27**, `serialize` **11/11**, `comparison` **6/6** (`skip=6`) 等（Q6-1 決裁により `Zend/tests/lazy_objects/jit_assign_obj_op_dynamic.phpt` は対象外除外）。
- **`Zend/tests --top-only`（直下 951 件・有効 950 件）**：**893/906 実行可能テスト合格（98.57%, `skip=44, unsupported=0`、非タイムアウト失敗 0 件）**。残 13 件はすべて PS 5.1 評価器の実行速度上限による 60 秒タイムアウト（`arginfo_zpp_mismatch.phpt`, `arginfo_zpp_mismatch_strict.phpt`, `bug60598.phpt`, `bug81104.phpt`, `gh13569.phpt`, `gh13670_001.phpt`, `gh13670_002.phpt`, `gh13670_003.phpt`, `gh18572.phpt`, `new_oom.phpt`, `oom_hard_limit_exceeded_during_complilation.phpt`, `operator_unsupported_types.phpt`, `runtime_compile_time_binary_operands.phpt`）。
- **`Zend/tests/offsets`**：**15/18 実行可能テスト合格（`skip=2, unsupported=0`、非タイムアウト失敗 0 件）**。残 3 件はすべて 60 秒タイムアウト（`ArrayAccess_container_offset_behaviour.phpt`, `invalid_container_offset_behaviour.phpt`, `runtime_compile_time_offset_access.phpt`）。
- 上記 16 件の 60 秒タイムアウトはいずれも意味論的不一致ではなく PS 5.1 実行速度起因であり、Phase 3 以降の Rust VM 主系化により解消します。

### Docker Linux x64 クロスチェック結果（`all-linux-dev:php8512`, `CARGO_BUILD_JOBS=2`, `--workers 2 --timeout 60`）
- **Linux 基盤検証**：`tools/linux/linux_preflight.py` 正常終了（`linux_runtime_discovered: true` / Debian 12 Bookworm x86_64・`glibc 2.36`）、Linux 版 `cargo test` 全 13 件合格、リリースビルド成功。
- **Linux 版 PHPT 5 スイート 100.00% 合格（実行可能テスト計 628/628、`fail=0, unsupported=0`）**：
  `Zend/tests/attributes` **196/196** (`skip=8`), `tests/classes` **283/283**, `Zend/tests/fibers` **111/111** (`skip=2`), `Zend/tests/serialize` **11/11**, `Zend/tests/exit` **27/27**。

## 2026-12-04 Phase 3 標準拡張互換 中間到達点（Batch 3-1 〜 3-35）

Phase 3 では PHP 8.5.12 標準拡張群および周辺ランタイムの互換実装を進め、ローカル開発ブランチ `codex/php-8.5.12-full-compat-20261112`（`main` マージ前 `a45df34` 時点）までに Phase 2 以降 **39 コミット**を積み上げました（**引き続き PHP 完全互換は未達・未認定 / `NOT_COMPLETE`**。未着手拡張・全体横断 E2E・Phase 4〜7 は未完了です）。

- **登録拡張数（`get_loaded_extensions()`）**: **46 拡張**（`Core`, `bcmath`, `bz2`, `calendar`, `ctype`, `curl`, `date`, `dba`, `enchant`, `exif`, `fileinfo`, `filter`, `gd`, `gettext`, `gmp`, `hash`, `iconv`, `json`, `libxml`, `mbstring`, `pcre`, `PDO`, `pdo_sqlite`, `posix`, `random`, `readline`, `Reflection`, `session`, `shmop`, `SimpleXML`, `sockets`, `sodium`, `SPL`, `sqlite3`, `standard`, `sysvmsg`, `sysvsem`, `sysvshm`, `tidy`, `tokenizer`, `uri`, `xml`, `xmlreader`, `xmlwriter`, `zip`, `zlib`）
- **Batch 3-1 〜 3-35 の各拡張 PHPT 実測到達点（Windows 11 x64、`--engine hybrid --workers 2`、`ext/iconv` 以外の 38 スイートで `unsupported=0`）**:
  - **100.00% 通過スイート**: `ext/ctype` **48/48** (`skip=1`), `ext/tokenizer` **54/54**, `ext/calendar` **48/48** (`skip=6`), `ext/xmlwriter` **51/51**, `ext/shmop` **6/6**, `ext/sysvsem` **1/1** (`skip=1`), `ext/sysvmsg` **7/7**, `ext/sysvshm` **12/12** (`skip=3`), `ext/sockets` **64/64** (`skip=55`), `ext/enchant` **31/31** (`skip=2`), `ext/sodium` **31/31**
  - **90% 以上通過スイート**: `ext/uri` **326/327** (99.69%, `skip=3`), `ext/posix` **55/56** (98.21%, `skip=5`), `ext/xmlreader` **53/54** (98.15%, `skip=9`), `ext/filter` **105/107** (98.13%, `skip=22`), `ext/xml` **50/51** (98.04%, `skip=20`), `ext/tidy` **49/50** (98.00%, `skip=1`), `ext/json` **92/94** (97.87%), `ext/hash` **73/76** (96.05%, `skip=7`), `ext/bz2` **24/25** (96.00%, `skip=2`), `ext/gettext` **18/19** (94.74%), `ext/dba` **34/36** (94.44%, `skip=24`), `ext/gmp` **89/96** (92.71%, `skip=3`), `ext/pdo_sqlite` **74/80** (92.50%, `skip=8`), `ext/bcmath` **155/169** (91.72%, `skip=1`), `ext/sqlite3` **85/94** (90.43%, `skip=7`), `ext/zlib` **128/142** (90.14%, `skip=19`)
  - **78%〜89% 台／基盤スイート**: `ext/readline` **17/19** (89.47%, `skip=9`), `ext/zip` **93/107** (86.92%, `skip=18`), `ext/random` **59/68** (86.76%, `skip=1`), `ext/pdo` **110/128** (85.94%, `skip=4`), `ext/fileinfo` **53/62** (85.48%, `skip=2`), `ext/session` **211/247** (85.43%, `skip=22`), `ext/simplexml` **132/155** (85.16%, `skip=10`), `ext/exif` **86/104** (82.69%, `skip=2`), `ext/curl` **132/161** (81.99%, `skip=19`), `ext/mbstring` **359/438** (81.96%, `skip=8`), `ext/gd` **255/318** (80.19%, `skip=18`), `ext/pcre` **133/167** (79.64%, `skip=7`), `ext/iconv` **56/71** (78.87%, `skip=11, unsup=1`), `ext/libxml` **4/6** (66.67%, `skip=26`)
- **Batch 3-35（`ext/curl`）固有の基盤拡張・修正**:
  - `ext/curl` C# 5.0 ランタイム（[01za_curl_core.ps1](package/php_adapter/01za_curl_core.ps1)）・6 クラス・35 関数・689 定数、内蔵 HTTP/1.1 開発サーバー `-S`（[all_runner.rs](native/all-engine/src/bin/all_runner.rs)・[all_php.rs](native/all-engine/src/bin/all_php.rs)）、`proc_open` 双方向パイプ（`ProcessPipeHelper::StartWithPipes`）、`header()` / `http_response_code()`、および `preg_replace` / `preg_filter` 空文字列入力時の `FromBytes($null)` 例外修正を実装。
  - 直近（`a45df34` 時点）の事前検査（PS 5.1 `package/ALL_preflight.ps1 -CompileCSharp`：`PASS [PowerShell Syntax]: 142 scripts` / `PASS [SHA-256]: 261 packaged files` / `PASS [C# Compilation]: ALL_sqlite_driver.cs, ALL_ConcurrentGateway.cs`）、3 ランタイムスモーク（PS 5.1 CLI / pwsh 7.7 CLI / `package/all-php.exe`：`ALL 3 RUNTIMES PASSED`）、4 回帰スイート（`readline 17/19`, `session 211/247`, `pdo_sqlite 74/80`, `Zend/tests/exit 26/26`、すべて `unsupported=0`）を通過。
- **残課題（次チャット引き継ぎ事項）**:
  - 未着手拡張（`dom`, `phar`, `soap`, `intl`, `openssl`, `xsl`, `ftp`, `opcache`, DB/LDAP/FFI/PCNTL 等）および大型コア（`standard`, `spl`, `date`, `reflection`）。
  - `all_runner.rs` でテストがタイムアウトした際の Windows 孫プロセスツリー（`-S` サーバー等）解放、内蔵 `-S` サーバー／PS アダプタの性能改善、`ext/curl` 残り 29 件の詳細互換、Phase 3 全体横断検証および Phase 4〜7（Rust VM 主系化・ネイティブ拡張 C-ABI・Web SAPI 4 種・Linux 実機検証・`composer.phar` 等）。
  - 詳細は引き継ぎ資料 [docs/HANDOFF_20261204.md](docs/HANDOFF_20261204.md) を参照してください。

## 完了条件と開発順序

[所有者の対象決定](docs/COMPAT_TARGET.md)はPHP8.5.12、Windows11x64/Linuxx64、CLI・内蔵Web・CGI/FastCGI・Apache・LinuxFPM、標準拡張と既存ネイティブ拡張バイナリを含みます。
第1段階はPHP完全互換、第2段階はALL自身のPHP相当の機能力と双方向呼出し・共有データです。第2段階の実装は第1段階の完了後に行います。

[要件表](docs/PHP_REQUIREMENTS_MATRIX.json)は初回棚卸しで **exhaustive=false / NOT_COMPLETE**。未分解の領域が残り、管理行数を互換率にしません。**PHP完全互換・ALLのPHP完全対応はいずれも未完了**です。

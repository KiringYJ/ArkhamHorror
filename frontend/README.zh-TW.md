# 繁體中文（台灣）

在「設定」選擇「繁體中文（台灣）」。第一次開啟時會識別 zh-TW 和 zh-Hant-TW。保留既有的 zh、zh-cn 與其他語言選項。自行部署想要預選繁中，可在編譯前設定 VITE_DEFAULT_LANGUAGE=zh-tw。瀏覽器已儲存的選擇優先。

## 程式與資料

- 原生 Vue I18n 使用 src/locales/zh-tw.ts、zh-tw/base.json、zh-tw/campaigns.json。正式介面和人工修正放在這裡。未翻譯的訊息回到英文。
- 網頁卡牌及原生語言目錄共用 public/cards_zh.json。原始檔、圖片與 zh、zh-cn 都不改。正反面和異版以卡號對應，禁止用同名卡直接替代。
- 網頁可在編譯前載入 translation-private/zh-tw.generated.json。此檔已排除於 Git，輸出只含差異與補充訊息。原生語言目錄不讀這份本機資料。網頁會把補充資料送給該站使用者，請先確認閱覽及散布權限。檔名中的 private 只表示排除於版本控制。
- 這個功能可獨立於 Windows 控制台使用。單套用變更會取得原生介面與現有卡表。欲重現 Windows 試玩版的劇情與遊玩提示，請執行下方含 --dictionary 的流程。

## 產生、檢查及更新

使用專案指定的 Node 版本，以下指令均在 frontend 執行。可單獨執行資料比對，過程不下載檔案。

    node scripts/zh-tw.mjs --report translation-private/base.json
    node scripts/zh-tw.mjs --dictionary ../../opencc --check-primary --apply --report translation-private/play.json
    node scripts/zh-tw.mjs --dictionary ../../opencc --check
    node --test tests/zhTW.test.mjs tests/localeMarkup.test.mjs

--dictionary 指向 OpenCC 的 data/dictionary 目錄（STCharacters、STPhrases、TWVariants、TWVariantsPhrases 四個 txt 檔）。重現版使用 https://github.com/BYVoid/OpenCC/tree/6ec93bf4313c660b3e47ae275670c28eebde6aff/data/dictionary 。只處理指定介面和核心到第六循環缺少的訊息。先找現有中文，遇到需要轉換的字串才套用詞典及台灣用語。自動結果是待校稿草稿。卡文不做簡繁轉換。劇本選單名稱直接對應中文劇本參考卡。以英文索引檢查變數，有差異的項目保留英文。報告中的 play.gaps、play.provenance 和 play.counts 可供校對。ready 包含不需翻譯的符號及連結，draft 包含直接沿用的待審文字。字串覆蓋率無法衡量規則正確性。

--check-primary 檢查 01 至 05 卡號的名稱、規則文字及這批戰役和操作訊息。只在使用 --dictionary 時有效。--fail-on-missing 額外要求整個卡表的名稱及規則欄位都有中文，第一版不使用這一關。核心到第四循環的檢查不包括重返系列、獨立劇本或新版第二章。第七至十循環沿用既有檔案。

## 外部資料及人工審核

另備一份可使用的 Kamalisk/arkhamdb-json-data 副本，包含 pack/、translations/zh/pack/、translations/zh/packs.json，或只使用人工審核檔。下列命令只做比對。沒有 --apply 時不會寫入建置用檔案。

    node scripts/zh-tw.mjs --data ../../arkhamdb-json-data --dictionary ../../opencc --review ../../my-review.json --report translation-private/compare.json

- 以 code、版本、包名代碼、位置、異版與重印關係比對。若外部英文有卡名、類型、經驗值，也要相符。拒絕互相衝突的來源。逐欄看 rows[].fields、differs、edition、warnings 及 extraExternalCodes。漢字檢查只篩出明顯缺譯，專有名詞、標點也可能被標記。
- repo-zh-unverified 是原庫尚無逐欄官方證明的中文。repo-zh-face-reviewed 是單面卡 06132 將背面欄現有中文用於正面，僅在兩欄雜湊都吻合時使用。db-zh-community 是外部社群資料。missing 表示沒有已識別的中文。
- print-transcription-1943 專指 https://github.com/Kamalisk/arkhamdb-json-data/pull/1943 的五個第二章調查員牌組。依提交者說明為繁中實卡謄錄校訂，僅在檔案指紋相符時採用。其他中文來源未逐筆核對前不標為官方。該 PR 不涵蓋第一版的 01 至 05 卡號。
- 人工檔是 JSON 物件，可有 cards 與 guides 兩個陣列。每筆均須 kind 和可追溯的 reference。kind 可填 official-reviewed（已人工對照指定官方版本）、community-reviewed（社群核對）、contributor（自行補譯）。官方核對可覆寫卡片欄位。其他補譯只填缺漏，若與新上游譯文不合，腳本停止並要求比對。手工維護的原生介面優先於外部劇情補充。
- cards 每筆另填 code、從報告複製的 edition 及 fields 物件。fields 只填要調整的欄位，如 name、text 或 back_text。guides 每筆另填相對於 src/locales/en 的 file（例如 nightOfTheZealot/scenarios/theGathering.json）、用點連接的 key、text、英文原字串 UTF-8 的 SHA-256 小寫十六進位值 englishSha256。英文改版、參數不符及重複資料會停止匯入。請另外保留人工輸入檔和出處，勿編輯 generated.json。
- 更新上游後，先以相同參數比對報告，人工解決衝突，再加入 --apply。接著改為 --check 比對產物。每次都要指定原有的 --review、--data、--dictionary，因為產物會整份重建。參考 https://arkhamdb.com/api/ 和資料提供者的權利說明。資料可讀取不表示可另行發行整份卡文、劇情或卡圖。PR 中不要放入未取得再散布授權的資料。

## 完整專案驗證

    npm ci --ignore-scripts
    npm run slim-cards
    node --test tests/zhTW.test.mjs tests/language.test.mjs tests/dbCards.test.mjs tests/localeMarkup.test.mjs
    npm run test:locale-catalog
    node scripts/locale-catalog/generator-launcher.mjs generate.mjs
    npm run build
    node scripts/locale-catalog/generator-launcher.mjs verify-dist.mjs --publish

在瀏覽器檢查從繁中切到英文、zh 和 zh-cn 再切回繁中。另測兩個不同玩家加入同一房間、選不同調查員、完成一個行動、關房後用原帳號續玩。不要把譯文比對或模擬測試當成多人實測。

# Arkham Host 1.2.1 · Windows x64

房主安裝 Docker Desktop，切換至 Linux 容器後，執行本資料夾的 `Start.cmd`。朋友使用瀏覽器加入。操作、備份及更新步驟請見[使用說明](使用說明.txt)，建置版本與資料來源見 [VERSION.txt](VERSION.txt)。

## 版本與開發

- 這是可獨立複製的 Windows 1.2.1 工具，沿用繁中 1.2。原發行檔內的 32 個檔案保留原樣。原始資料庫和金鑰留在房主電腦，不要提交設定、記錄或備份。
- 遊戲的繁中實作位於本分支的 [frontend](../../frontend/README.zh-TW.md)。先在該處修改及測試。編譯時產生的譯文和外部卡表不納入版控。
- 開房工具從 [固定版本](https://github.com/KiringYJ/ArkhamHorror/tree/0a42eb823c174c6189c035f82673fb1f80b369c3) 建置，套用 [app/native/zh-tw.patch](app/native/zh-tw.patch)。直接修改工作目錄的 frontend 不會自動改變開房工具建出的網頁。本分支已包含該差異，不要在本分支重複套用。
- 更新繁中變更後，如基準仍相同，可在儲存庫根目錄使用以下指令重建開房工具內的差異檔。先確認差異只含要交付的修改。指令以已提交的 HEAD 為準。

```sh
git diff --binary --full-index --output=tools/ArkhamHost/app/native/zh-tw.patch 0a42eb823c174c6189c035f82673fb1f80b369c3 HEAD -- frontend scripts/validate-locale-catalog.py
```

## 交接時的測試結果

Windows 已通過本機三人自測、單人遊玩及關房後續玩。三人自測使用獨立資料庫。以下指令可在本目錄執行離線測試。

```sh
python -I -B -m unittest discover -s tests
node --test tests/panel.test.cjs
```

### 尚待排查的外網註冊

受邀者通過信箱驗證後可到註冊頁。送出後曾停在原頁，登入曾顯示信箱或密碼錯誤，登入頁也曾反覆顯示遊戲服務無法連線。外網雙人入座與連續遊玩尚待驗證。

1. [SignUp.vue](../../frontend/src/views/SignUp.vue) 捕捉錯誤後設定 signUpError，目前範本未顯示此值。[SignIn.vue](../../frontend/src/views/SignIn.vue) 每五秒檢查 /health，且將驗證請求的例外統一顯示成帳密錯誤。尚無實際回應碼可判斷原因。
2. 建議在同一時段比對本機與受邀瀏覽器的 GET /health、GET /api/v1/capabilities，並確認 POST /api/v1/register、POST /api/v1/authenticate、GET /api/v1/whoami 是否抵達服務、回應狀態及有無重新導向。
3. 記錄時只保留時間、端點路徑和狀態碼。不要公開請求內容、標頭、憑證、完整網址、個人信箱或未遮蔽的瀏覽器網路紀錄。

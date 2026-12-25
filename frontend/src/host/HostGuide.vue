<script setup lang="ts">
import { ref } from 'vue'
defineProps<{ sharingEnabled: boolean }>()
const guide = ref<HTMLDialogElement>()
defineExpose({ open: () => guide.value?.showModal() })
</script>
<template>
  <dialog ref="guide" id="guide" aria-labelledby="guideTitle">
    <form method="dialog"><button aria-label="關閉" class="link">×</button></form>
    <div class="kicker">操作指南</div>
    <h2 id="guideTitle">開房說明</h2>
    <ol>
      <li>
        啟動遊戲，先按「三人自測」可檢查本機連線、匯入試玩牌組、開始戰役與備份還原。這會另開測試資料庫，無須找朋友或填信箱。
      </li>
      <li>
        按「開啟遊戲」並註冊本機遊戲帳號。建立新遊戲時選總人數與「與好友一起」。例如你和兩位朋友一起玩，就選 3。
      </li>
      <li v-if="sharingEnabled">
        在遊戲大廳複製邀請，回控制台填朋友信箱，按「開放邀請」。把大廳連結貼進欄位，複製轉換後的網址給朋友。
      </li>
      <li v-if="sharingEnabled">
        朋友在瀏覽器用受邀信箱收驗證碼，通過後各自註冊或登入遊戲。若登入後停在首頁，請再開一次原邀請連結，按加入或認領座位。
      </li>
      <li v-else>
        Quick Tunnel 開放邀請目前暫停。Cloudflare 驗證後的連線可能立即失效，請追蹤
        <a href="https://github.com/cloudflare/cloudflared/issues/1752" target="_blank" rel="noreferrer">Cloudflare 問題 #1752 ↗</a>。
        遠端遊玩請直接部署到 VPS。請管理員在「使用者」建立一次性註冊連結，私下傳給新玩家。註冊後再用大廳連結入座。部署步驟請見專案中的 <code>docs/vps.md</code>。
      </li>
      <li>
        結束本機遊玩時按「備份並關房」。下次開房後用原本遊戲帳號登入，就能從首頁繼續。
      </li>
    </ol>
    <p class="fine">
      只邀請信任的朋友。受邀者可存取整個遊戲站台。請勿分享控制台網址、啟動視窗截圖或 127.0.0.1
      開頭的本機連結。
    </p>
    <details>
      <summary>第一次啟動或從舊版升級</summary>
      <div class="body">
        <p>
          房主先啟動 Docker，確認引擎可執行 Linux
          容器。首次啟動需要下載並編譯繁中網頁，可在啟動視窗查看進度。遊玩時請保留該視窗，避免電腦進入睡眠。
        </p>
        <p>
          升級前先在舊版按「備份並關房」，完成後按「關閉控制台」。用同一台電腦的原帳號執行新版啟動腳本（Windows
          用 Start-Host.ps1，Linux 用 start-host.sh）。原有進度會自動沿用，無須還原備份。
        </p>
      </div>
    </details>
    <details>
      <summary>選擇戰役與匯入試玩牌組</summary>
      <div class="body">
        <p>
          第一次玩可從核心戰役開始。每人選一位不同的調查員，按「下載核心試玩牌組」取得自己的 JSON
          檔。<template v-if="sharingEnabled">開放邀請後，可將「朋友用的試玩牌組頁」連結傳給朋友。</template>
        </p>
        <p>
          登入後到「我的牌組」新增牌組，選擇從檔案匯入並儲存。試玩牌組已放入固定的基礎弱點，正式戰役請依規則隨機抽取。
        </p>
        <p>
          滑鼠移到卡牌上或長按即可查看卡文。部分劇情與操作提示由既有中文轉換，缺譯處保留原文。卡圖維持原樣，可在遊戲設定切換語言核對。
        </p>
      </div>
    </details>
    <details v-if="sharingEnabled">
      <summary>朋友收不到邀請或無法入座</summary>
      <div class="body">
        <p>
          控制台不會自動寄出邀請。房主須自行傳送轉換後的 trycloudflare.com 連結，保留結尾的 /join 或
          /claim-seat。若要修改信箱名單，先按「停止分享」，重新開放後傳送新網址。
        </p>
        <p>
          朋友開啟連結後，用名單內的信箱收取 Cloudflare
          驗證碼，再各自登入遊戲帳號。遊戲無法寄送重設密碼信，請妥善保存密碼。若只看到首頁，請在同一個瀏覽器重新開啟完整邀請連結。
        </p>
      </div>
    </details>
    <details>
      <summary>關房、續玩與還原備份</summary>
      <div class="body">
        <p>
          等大家停止操作後按「備份並關房」，確認完成再按「關閉控制台」。只關閉瀏覽器分頁，遊戲仍會執行。
          <template v-if="sharingEnabled">下次開放邀請後可將邀請欄留空，複製新的首頁網址給原班玩家。</template>
        </p>
        <p>
          若要回到先前的進度，請停止分享、關閉遊戲分頁並保持本機遊戲執行。在「戰役備份」選擇日期，按「還原所選備份」。所有玩家的帳號、牌組與戰役都會回到該時間點，還原後請重新登入。
        </p>
        <p>
          按「開啟備份資料夾」，將同名的 .dump 和 .sha256
          檔一起另存。備份未加密，含私人帳號資料，請勿公開。自備圖檔須另外保存。
        </p>
      </div>
    </details>
    <p class="fine" v-if="sharingEnabled">
      臨時連線適合朋友間短期遊玩，連線品質可能波動。<a
        target="_blank"
        rel="noreferrer"
        href="https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/"
        >了解 Quick Tunnel ↗</a
      >
    </p>
  </dialog>
</template>

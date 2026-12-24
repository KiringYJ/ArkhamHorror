import { createApp } from 'vue'
import HostPanel from './HostPanel.vue'
import './panel.css'
import { sessionKey, useController } from './controller'

if (location.hash) {
  sessionStorage.setItem(sessionKey, location.hash.slice(1))
  history.replaceState(null, '', '/')
}
createApp(HostPanel, { controller: useController(sessionStorage.getItem(sessionKey) || '') }).mount(
  '#app',
)

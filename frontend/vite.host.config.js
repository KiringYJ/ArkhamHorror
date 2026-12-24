import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'

// The host serves a small allowlist of files even while the game stack is down.
// Use a separate root so game data and plugins never enter the host bundle.
export default defineConfig({
  root: 'src/host',
  plugins: [vue()],
  build: {
    outDir: '../../dist-host',
    emptyOutDir: true,
    rollupOptions: {
      output: { entryFileNames: 'panel.js', assetFileNames: 'panel[extname]' },
    },
  },
})

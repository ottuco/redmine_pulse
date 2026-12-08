import { fileURLToPath, URL } from 'node:url'
import tailwindcss from '@tailwindcss/vite'
import vue from '@vitejs/plugin-vue'
import { defineConfig } from 'vite'

// The build goes straight into the plugin's assets, which are committed (the server has no Node): one script, one
// stylesheet, and the font next to the stylesheet. Redmine 6.1 serves plugins/glance/assets/<dir>/<file> as
// plugin_assets/glance/<dir>/<file> and Redmine 7.0 as plugin_assets/glance/<file>, so only a font that sits in the
// same folder as the stylesheet (and is referenced as ./name) is found by both.
export default defineConfig({
  base: './',
  plugins: [vue(), tailwindcss()],
  resolve: { alias: { '@': fileURLToPath(new URL('./src', import.meta.url)) } },
  build: {
    outDir: '../assets',
    emptyOutDir: false,
    cssCodeSplit: false,
    assetsInlineLimit: 0,
    reportCompressedSize: false,
    rolldownOptions: {
      input: 'src/main.ts',
      output: {
        format: 'es',
        codeSplitting: false,
        entryFileNames: 'javascripts/glance.js',
        assetFileNames: (asset) => (asset.names.some((name) => name.endsWith('.css')) ? 'stylesheets/glance.css' : 'stylesheets/[name]-[hash][extname]'),
      },
    },
  },
})

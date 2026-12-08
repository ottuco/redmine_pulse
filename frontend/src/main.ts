import { createApp } from 'vue'
import App from '@/App.vue'
import { configureApi, createClient } from '@/api/client'
import { pathsFor, readConfig } from '@/config'
import { createPulseRouter } from '@/router'
import './styles.css'

const el = document.getElementById('pulse')
if (el) {
  const config = readConfig(el)
  const paths = pathsFor(config)
  configureApi(createClient(config.api, paths))
  createApp(App, { config }).use(createPulseRouter(paths.base)).mount(el)
}

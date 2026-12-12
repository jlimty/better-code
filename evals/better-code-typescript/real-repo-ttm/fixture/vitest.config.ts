import {fileURLToPath} from 'node:url'
import {defineConfig} from 'vitest/config'

// The tests import 'src/...', '__fixtures__/...' and '__tests__/...' from the
// project root, which Vite 3 resolved on its own and current Vite does not.
export default defineConfig({
  resolve: {
    alias: {
      src: fileURLToPath(new URL('./src', import.meta.url)),
      __fixtures__: fileURLToPath(new URL('./__fixtures__', import.meta.url)),
      __tests__: fileURLToPath(new URL('./__tests__', import.meta.url)),
    },
  },
})

import { defineConfig } from 'vite';
import { devBackend } from './src/opposition/devBackend';
export default defineConfig({
  base: './',
  plugins: [devBackend()],
  test: { environment: 'node', globals: true, include: ['tests/**/*.test.ts'] },
} as any);

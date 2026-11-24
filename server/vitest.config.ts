import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    include: ['src/**/*.test.ts', 'test/**/*.test.ts'],
    env: {
      NODE_ENV: 'test',
      DATABASE_URL: 'mysql://test:test@localhost:3307/growth_test',
      JWT_ACCESS_SECRET: 'test-secret-that-is-definitely-long-enough-123',
    },
  },
});

// PM2 process file for the VPS (nginx → 127.0.0.1:3020). Secrets live in server/.env, not here.
module.exports = {
  apps: [
    {
      name: 'growth-api',
      cwd: __dirname,
      script: 'dist/server.js',
      instances: 1,
      exec_mode: 'fork',
      max_memory_restart: '300M',
      env: { NODE_ENV: 'production' },
      time: true,
    },
  ],
};

const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const path = require('path');
const prisma = require('./src/config/db');

const authRoutes = require('./src/routes/auth_routes');
const attendanceRoutes = require('./src/routes/attendance_routes');
const announcementRoutes = require('./src/routes/announcement_routes');
const siteRoutes = require('./src/routes/site_routes');
const userRoutes = require('./src/routes/user_routes');

const app = express();

// Middleware
app.use(helmet({
  crossOriginResourcePolicy: { policy: "cross-origin" }
}));
app.use(cors({
  origin: '*',
  methods: ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS'],
  allowedHeaders: ['Content-Type', 'Authorization', 'Accept'],
  credentials: false,
}));
app.use(express.json());
app.use(express.urlencoded({ extended: true }));

// Serve uploaded files
app.use('/uploads', express.static(path.join(__dirname, 'uploads')));

// Routes
app.use('/attendance', attendanceRoutes);
app.use('/auth', authRoutes);
app.use('/announcements', announcementRoutes);
app.use('/sites', siteRoutes);
app.use('/users', userRoutes);

// Health check
app.get('/health', (req, res) => {
  res.json({ status: 'OK', message: 'Server is running' });
});

// Error handling
app.use((err, req, res, next) => {
  console.error('Error:', err);
  res.status(err.status || 500).json({
    success: false,
    message: err.message || 'Internal server error',
  });
});

// 404 handler
app.use((req, res) => {
  res.status(404).json({
    success: false,
    message: 'Route not found',
  });
});

const PORT = process.env.PORT || 3000;
const HOST = process.env.HOST || '0.0.0.0';

const server = app.listen(PORT, HOST, () => {
  console.log(`Server is running on http://${HOST}:${PORT}`);
  console.log(`Local access: http://localhost:${PORT}`);
  console.log(`Network access: http://192.168.0.101:${PORT}`);

  // Initialize Aadhaar OTP infrastructure asynchronously (doesn't block server startup)
  (async () => {
    try {
      const { validateAadhaarEnv } = require('./src/services/aadhaar/env_validator');
      const { initializeTokenManager } = require('./src/services/aadhaar/token_manager');
      const { startAadhaarCron } = require('./src/services/aadhaar/cron');

      validateAadhaarEnv();
      await initializeTokenManager();
      startAadhaarCron();
      console.log('[Aadhaar] Token manager and cron scheduler initialized.');
    } catch (error) {
      console.error('[Aadhaar] Initialization failed:', error.message);
      console.warn('[Aadhaar] Server will continue running. Aadhaar OTP features may be unavailable.');
    }
  })();
});

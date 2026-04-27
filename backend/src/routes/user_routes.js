const express = require('express');
const router = express.Router();
const userController = require('../controllers/user_controller');
const { authMiddleware } = require('../middlewares/auth_middleware');
const { requireRole } = require('../middlewares/role_middleware');

/**
 * @route   GET /users/unassigned
 * @desc    Get workers not assigned to any site
 * @access  Private
 */
router.get(
    '/unassigned',
    authMiddleware,
    userController.getUnassignedWorkers,
);

/**
 * @route   GET /users/site-coordinators
 * @desc    Get all site coordinators (admin only)
 * @access  Private
 */
router.get(
    '/site-coordinators',
    authMiddleware,
    userController.getSiteCoordinators,
);

/**
 * @route   GET /users/my-site-assignment
 * @desc    Get current user's site assignment
 * @access  Private
 */
router.get(
    '/my-site-assignment',
    authMiddleware,
    userController.getMyCurrentSiteAssignment,
);

/**
 * @route   PATCH /users/promote/:userId
 * @desc    Promote an unassigned worker to site coordinator
 * @access  Private (Admin, DEE)
 */
router.patch(
    '/promote/:userId',
    authMiddleware,
    requireRole('admin', 'dee'),
    userController.promoteUser,
);

/**
 * @route   GET /users/unassigned-coordinators
 * @desc    Get site coordinators not assigned to any site
 * @access  Private (Admin, DEE)
 */
router.get(
    '/unassigned-coordinators',
    authMiddleware,
    requireRole('admin', 'dee'),
    userController.getUnassignedCoordinators,
);

/**
 * @route   PATCH /users/demote/:userId
 * @desc    Demote a site coordinator back to worker
 * @access  Private (Admin, DEE)
 */
router.patch(
    '/demote/:userId',
    authMiddleware,
    requireRole('admin', 'dee'),
    userController.demoteUser,
);

/**
 * @route   GET /users/unassigned-dees?siteId=xxx
 * @desc    Get DEEs not assigned to a specific site
 * @access  Private (EE)
 */
router.get(
    '/unassigned-dees',
    authMiddleware,
    requireRole('ee', 'admin'),
    userController.getUnassignedDees,
);

/**
 * @route   GET /users/unassigned-aes?siteId=xxx
 * @desc    Get AEs not assigned to a specific site
 * @access  Private (DEE)
 */
router.get(
    '/unassigned-aes',
    authMiddleware,
    requireRole('dee', 'admin'),
    userController.getUnassignedAes,
);

module.exports = router;

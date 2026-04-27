const express = require('express');
const router = express.Router();
const siteController = require('../controllers/site_controller');
const { authMiddleware } = require('../middlewares/auth_middleware');
const { requireRole } = require('../middlewares/role_middleware');

/**
 * @route   GET /sites/all
 * @desc    Get all sites (admin/se only)
 * @access  Private
 */
router.get(
    '/all',
    authMiddleware,
    requireRole('admin', 'se'),
    siteController.getAllSites,
);

/**
 * @route   GET /sites/my
 * @desc    Get sites for the authenticated user (role-aware)
 * @access  Private
 */
router.get(
    '/my',
    authMiddleware,
    siteController.getMySites,
);

/**
 * @route   GET /sites/without-coordinator
 * @desc    Get sites without a site coordinator assigned (admin/dee only)
 * @access  Private
 */
router.get(
    '/without-coordinator',
    authMiddleware,
    requireRole('admin', 'dee'),
    siteController.getSitesWithoutCoordinator,
);

/**
 * @route   GET /sites/:id/workers
 * @desc    Get workers assigned to a specific site
 * @access  Private
 */
router.get(
    '/:id/workers',
    authMiddleware,
    siteController.getWorkersBySite,
);

/**
 * @route   GET /sites/:id/dees
 * @desc    Get DEEs assigned to a specific site
 * @access  Private
 */
router.get(
    '/:id/dees',
    authMiddleware,
    siteController.getDeesForSite,
);

/**
 * @route   GET /sites/:id/aes
 * @desc    Get AEs assigned to a specific site
 * @access  Private
 */
router.get(
    '/:id/aes',
    authMiddleware,
    siteController.getAesForSite,
);

/**
 * @route   POST /sites/:id/assign-worker
 * @desc    Assign a worker to a specific site
 * @access  Private (admin, ae)
 */
router.post(
    '/:id/assign-worker',
    authMiddleware,
    requireRole('admin', 'ae', 'site_coordinator'),
    siteController.assignWorkerToSite,
);

/**
 * @route   DELETE /sites/:siteId/workers/:workerId
 * @desc    Remove a worker from a specific site
 * @access  Private (admin, ae)
 */
router.delete(
    '/:siteId/workers/:workerId',
    authMiddleware,
    requireRole('admin', 'ae', 'site_coordinator'),
    siteController.removeWorkerFromSite,
);

/**
 * @route   POST /sites/create
 * @desc    Create a new site (admin or EE)
 * @access  Private
 */
router.post(
    '/create',
    authMiddleware,
    requireRole('admin', 'ee'),
    siteController.createSite,
);

/**
 * @route   PATCH /sites/:id/status
 * @desc    Toggle site active/inactive status (admin or EE owner)
 * @access  Private
 */
router.patch(
    '/:id/status',
    authMiddleware,
    requireRole('admin', 'ee'),
    siteController.updateSiteStatus,
);

/**
 * @route   POST /sites/:id/assign-coordinator
 * @desc    Assign a site coordinator to a specific site (admin or DEE)
 * @access  Private
 */
router.post(
    '/:id/assign-coordinator',
    authMiddleware,
    requireRole('admin', 'dee'),
    siteController.assignCoordinatorToSite,
);

/**
 * @route   POST /sites/:id/assign-dee
 * @desc    Assign a DEE to a site (EE only)
 * @access  Private
 */
router.post(
    '/:id/assign-dee',
    authMiddleware,
    requireRole('ee'),
    siteController.assignDeeToSite,
);

/**
 * @route   DELETE /sites/:siteId/dee/:deeId
 * @desc    Remove a DEE from a site (EE only)
 * @access  Private
 */
router.delete(
    '/:siteId/dee/:deeId',
    authMiddleware,
    requireRole('ee'),
    siteController.removeDeeFromSite,
);

/**
 * @route   POST /sites/:id/assign-ae
 * @desc    Assign an AE to a site (DEE only)
 * @access  Private
 */
router.post(
    '/:id/assign-ae',
    authMiddleware,
    requireRole('dee'),
    siteController.assignAeToSite,
);

/**
 * @route   DELETE /sites/:siteId/ae/:aeId
 * @desc    Remove an AE from a site (DEE only)
 * @access  Private
 */
router.delete(
    '/:siteId/ae/:aeId',
    authMiddleware,
    requireRole('dee'),
    siteController.removeAeFromSite,
);

module.exports = router;

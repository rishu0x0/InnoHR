const siteService = require('../services/site_service');
const userService = require('../services/user_service');
const { sendSuccess, sendError } = require('../utils/response');

/**
 * GET /sites/my
 * Returns sites based on user role:
 * - worker/site_coordinator: sites from SiteUserAssignment
 * - ee: sites created by this EE
 * - dee: sites assigned via SiteDeeMap
 * - ae: sites assigned via SiteAeMap
 * - se/admin: all sites
 */
const getMySites = async (req, res) => {
    try {
        const userId = req.user.id;
        const userRole = (req.user.role || '').toLowerCase();

        let sites;

        switch (userRole) {
            case 'ee':
                sites = await siteService.getSitesForEE(userId);
                break;
            case 'dee':
                sites = await siteService.getSitesForDEE(userId);
                break;
            case 'ae':
                sites = await siteService.getSitesForAE(userId);
                break;
            case 'se':
            case 'admin':
                sites = await siteService.getAllSites();
                break;
            default:
                // worker, site_coordinator
                sites = await siteService.getSitesForUser(userId);
                break;
        }

        return sendSuccess(
            res,
            { sites },
            'Sites retrieved successfully',
        );
    } catch (error) {
        console.error('Error in getMySites:', error);
        return sendError(res, 'Failed to fetch sites', 500);
    }
};

/**
 * GET /sites/:id/workers
 * Returns workers assigned to a specific site
 */
const getWorkersBySite = async (req, res) => {
    try {
        const { id } = req.params;

        const workers = await userService.getUsersBySite(id);

        return sendSuccess(
            res,
            { workers },
            'Workers retrieved successfully',
        );
    } catch (error) {
        console.error('Error in getWorkersBySite:', error);
        return sendError(res, 'Failed to fetch workers', 500);
    }
};

/**
 * POST /sites/:id/assign-worker
 * Assign a worker to a specific site
 */
const assignWorkerToSite = async (req, res) => {
    try {
        const { id: siteId } = req.params;
        const { workerId } = req.body;

        if (!workerId) {
            return sendError(res, 'Worker ID is required', 400);
        }

        const assignment = await siteService.assignWorkerToSite(siteId, workerId);

        return sendSuccess(
            res,
            { assignment },
            'Worker assigned to site successfully',
        );
    } catch (error) {
        console.error('Error in assignWorkerToSite:', error);

        if (error.message === 'Worker is already assigned to this site') {
            return sendError(res, error.message, 400);
        }

        return sendError(res, error.message || 'Failed to assign worker to site', 500);
    }
};

/**
 * DELETE /sites/:siteId/workers/:workerId
 * Remove a worker from a specific site
 */
const removeWorkerFromSite = async (req, res) => {
    try {
        const { siteId, workerId } = req.params;

        const result = await siteService.removeWorkerFromSite(siteId, workerId);

        return sendSuccess(
            res,
            result,
            'Worker removed from site successfully',
        );
    } catch (error) {
        console.error('Error in removeWorkerFromSite:', error);

        if (error.message === 'Worker is not assigned to this site') {
            return sendError(res, error.message, 404);
        }

        if (error.message.startsWith('Cannot remove:')) {
            return sendError(res, error.message, 400);
        }

        return sendError(res, 'Failed to remove worker from site', 500);
    }
};

/**
 * GET /sites/all
 * Returns all sites (admin only)
 */
const getAllSites = async (req, res) => {
    try {
        const sites = await siteService.getAllSites();

        return sendSuccess(
            res,
            { sites },
            'All sites retrieved successfully',
        );
    } catch (error) {
        console.error('Error in getAllSites:', error);
        return sendError(res, 'Failed to fetch all sites', 500);
    }
};

/**
 * POST /sites/create
 * Create a new site (admin or EE)
 * If role=EE, auto-populates created_by_ee_id
 */
const createSite = async (req, res) => {
    try {
        const { code, name, address, latitude, longitude } = req.body;

        if (!name) {
            return sendError(res, 'Site name is required', 400);
        }

        const siteData = { code, name, address, latitude, longitude };

        // If the creator is an EE, set the created_by_ee_id
        const createdByEeId = req.user.role === 'ee' ? req.user.id : null;

        const site = await siteService.createSite(siteData, createdByEeId);

        return sendSuccess(
            res,
            { site },
            'Site created successfully',
            201
        );
    } catch (error) {
        console.error('Error in createSite:', error);

        if (error.message === 'Site code already exists') {
            return sendError(res, error.message, 400);
        }

        return sendError(res, 'Failed to create site', 500);
    }
};

/**
 * PATCH /sites/:id/status
 * Toggle site active/inactive status
 */
const updateSiteStatus = async (req, res) => {
    try {
        const { id } = req.params;
        const { is_active } = req.body;

        if (typeof is_active !== 'boolean') {
            return sendError(res, 'is_active field must be a boolean', 400);
        }

        const site = await siteService.updateSiteStatus(id, is_active, req.user.id, req.user.role);

        return sendSuccess(
            res,
            { site },
            `Site ${is_active ? 'activated' : 'deactivated'} successfully`,
        );
    } catch (error) {
        console.error('Error in updateSiteStatus:', error);

        if (error.message === 'Site not found') {
            return sendError(res, error.message, 404);
        }

        if (error.message.startsWith('You can only')) {
            return sendError(res, error.message, 403);
        }

        return sendError(res, 'Failed to update site status', 500);
    }
};

/**
 * GET /sites/without-coordinator
 * Returns sites that don't have a site coordinator assigned
 */
const getSitesWithoutCoordinator = async (req, res) => {
    try {
        const sites = await siteService.getSitesWithoutCoordinator();

        return sendSuccess(
            res,
            { sites },
            'Sites without coordinator retrieved successfully',
        );
    } catch (error) {
        console.error('Error in getSitesWithoutCoordinator:', error);
        return sendError(res, 'Failed to fetch sites without coordinator', 500);
    }
};

/**
 * POST /sites/:id/assign-coordinator
 * Assign a site coordinator to a specific site
 */
const assignCoordinatorToSite = async (req, res) => {
    try {
        const { id: siteId } = req.params;
        const { coordinatorId } = req.body;

        if (!coordinatorId) {
            return sendError(res, 'Coordinator ID is required', 400);
        }

        const assignment = await siteService.assignCoordinatorToSite(siteId, coordinatorId);

        return sendSuccess(
            res,
            { assignment },
            'Coordinator assigned to site successfully',
        );
    } catch (error) {
        console.error('Error in assignCoordinatorToSite:', error);

        if (error.message === 'Coordinator is already assigned to this site' ||
            error.message.startsWith('Coordinator is already assigned to site:')) {
            return sendError(res, error.message, 400);
        }

        return sendError(res, 'Failed to assign coordinator to site', 500);
    }
};

/**
 * POST /sites/:id/assign-dee
 * Assign a DEE to a site (EE only)
 */
const assignDeeToSite = async (req, res) => {
    try {
        const { id: siteId } = req.params;
        const { deeId } = req.body;

        if (!deeId) {
            return sendError(res, 'DEE ID is required', 400);
        }

        const mapping = await siteService.assignDeeToSite(siteId, deeId, req.user.id);

        return sendSuccess(
            res,
            { mapping },
            'DEE assigned to site successfully',
        );
    } catch (error) {
        console.error('Error in assignDeeToSite:', error);
        return sendError(res, error.message || 'Failed to assign DEE to site', 400);
    }
};

/**
 * DELETE /sites/:siteId/dee/:deeId
 * Remove a DEE from a site (EE only)
 */
const removeDeeFromSite = async (req, res) => {
    try {
        const { siteId, deeId } = req.params;
        const result = await siteService.removeDeeFromSite(siteId, deeId, req.user.id);
        return sendSuccess(res, result, 'DEE removed from site successfully');
    } catch (error) {
        console.error('Error in removeDeeFromSite:', error);
        return sendError(res, error.message || 'Failed to remove DEE', 400);
    }
};

/**
 * POST /sites/:id/assign-ae
 * Assign an AE to a site (DEE only)
 */
const assignAeToSite = async (req, res) => {
    try {
        const { id: siteId } = req.params;
        const { aeId } = req.body;

        if (!aeId) {
            return sendError(res, 'AE ID is required', 400);
        }

        const mapping = await siteService.assignAeToSite(siteId, aeId, req.user.id);

        return sendSuccess(
            res,
            { mapping },
            'AE assigned to site successfully',
        );
    } catch (error) {
        console.error('Error in assignAeToSite:', error);
        return sendError(res, error.message || 'Failed to assign AE to site', 400);
    }
};

/**
 * DELETE /sites/:siteId/ae/:aeId
 * Remove an AE from a site (DEE only)
 */
const removeAeFromSite = async (req, res) => {
    try {
        const { siteId, aeId } = req.params;
        const result = await siteService.removeAeFromSite(siteId, aeId, req.user.id);
        return sendSuccess(res, result, 'AE removed from site successfully');
    } catch (error) {
        console.error('Error in removeAeFromSite:', error);
        return sendError(res, error.message || 'Failed to remove AE', 400);
    }
};

/**
 * GET /sites/:id/dees
 * Get DEEs assigned to a site
 */
const getDeesForSite = async (req, res) => {
    try {
        const { id } = req.params;
        const dees = await siteService.getDeesForSite(id);
        return sendSuccess(res, { dees }, 'DEEs retrieved successfully');
    } catch (error) {
        console.error('Error in getDeesForSite:', error);
        return sendError(res, 'Failed to fetch DEEs', 500);
    }
};

/**
 * GET /sites/:id/aes
 * Get AEs assigned to a site
 */
const getAesForSite = async (req, res) => {
    try {
        const { id } = req.params;
        const aes = await siteService.getAesForSite(id);
        return sendSuccess(res, { aes }, 'AEs retrieved successfully');
    } catch (error) {
        console.error('Error in getAesForSite:', error);
        return sendError(res, 'Failed to fetch AEs', 500);
    }
};

module.exports = {
    getMySites,
    getAllSites,
    getWorkersBySite,
    assignWorkerToSite,
    removeWorkerFromSite,
    createSite,
    updateSiteStatus,
    getSitesWithoutCoordinator,
    assignCoordinatorToSite,
    assignDeeToSite,
    removeDeeFromSite,
    assignAeToSite,
    removeAeFromSite,
    getDeesForSite,
    getAesForSite,
};

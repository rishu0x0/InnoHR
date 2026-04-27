const userService = require('../services/user_service');
const { sendSuccess, sendError } = require('../utils/response');

/**
 * GET /users/unassigned
 * Returns workers who are not assigned to any site
 */
const getUnassignedWorkers = async (req, res) => {
    try {
        const workers = await userService.getUnassignedWorkers();

        return sendSuccess(
            res,
            { workers },
            'Unassigned workers retrieved successfully',
        );
    } catch (error) {
        console.error('Error in getUnassignedWorkers:', error);
        return sendError(res, 'Failed to fetch unassigned workers', 500);
    }
};

/**
 * GET /users/site-coordinators
 * Returns all site coordinators
 */
const getSiteCoordinators = async (req, res) => {
    try {
        const coordinators = await userService.getSiteCoordinators();

        return sendSuccess(
            res,
            { coordinators },
            'Site coordinators retrieved successfully',
        );
    } catch (error) {
        console.error('Error in getSiteCoordinators:', error);
        return sendError(res, 'Failed to fetch site coordinators', 500);
    }
};

/**
 * GET /users/my-site-assignment
 * Returns the current user's site assignment
 */
const getMyCurrentSiteAssignment = async (req, res) => {
    try {
        const userId = req.user.id;

        const assignment = await userService.getMyCurrentSiteAssignment(userId);

        return sendSuccess(
            res,
            { assignment },
            assignment ? 'Site assignment retrieved successfully' : 'No site assignment found',
        );
    } catch (error) {
        console.error('Error in getMyCurrentSiteAssignment:', error);
        return sendError(res, 'Failed to fetch site assignment', 500);
    }
};

/**
 * PATCH /users/promote/:userId
 * Promotes an unassigned worker to a site coordinator
 */
const promoteUser = async (req, res) => {
    try {
        const { userId } = req.params;

        const result = await userService.promoteUser(userId);

        return sendSuccess(
            res,
            { user: result },
            'User promoted successfully',
        );
    } catch (error) {
        console.error('Error in promoteUser:', error);

        if (error.message === 'Worker must be unassigned before promotion.' ||
            error.message === 'User is not a worker.' ||
            error.message === 'User not found.') {
            return sendError(res, error.message, 400);
        }

        return sendError(res, 'Failed to promote user', 500);
    }
};

/**
 * PATCH /users/demote/:userId
 * Demotes a site coordinator back to worker
 */
const demoteUser = async (req, res) => {
    try {
        const { userId } = req.params;

        const result = await userService.demoteUser(userId);

        return sendSuccess(
            res,
            { user: result },
            'User demoted successfully',
        );
    } catch (error) {
        console.error('Error in demoteUser:', error);

        if (error.message === 'User is not a site coordinator.' ||
            error.message === 'User not found.' ||
            error.message.startsWith('Cannot demote:')) {
            return sendError(res, error.message, 400);
        }

        return sendError(res, 'Failed to demote user', 500);
    }
};

/**
 * GET /users/unassigned-coordinators
 * Returns site coordinators who are not assigned to any site
 */
const getUnassignedCoordinators = async (req, res) => {
    try {
        const coordinators = await userService.getUnassignedCoordinators();

        return sendSuccess(
            res,
            { coordinators },
            'Unassigned coordinators retrieved successfully',
        );
    } catch (error) {
        console.error('Error in getUnassignedCoordinators:', error);
        return sendError(res, 'Failed to fetch unassigned coordinators', 500);
    }
};

/**
 * GET /users/unassigned-dees?siteId=xxx
 * Returns DEEs not assigned to a specific site (for EE dropdown)
 */
const getUnassignedDees = async (req, res) => {
    try {
        const siteId = req.query.siteId || null;
        const dees = await userService.getUnassignedDees(siteId);

        return sendSuccess(
            res,
            { dees },
            'Available DEEs retrieved successfully',
        );
    } catch (error) {
        console.error('Error in getUnassignedDees:', error);
        return sendError(res, 'Failed to fetch available DEEs', 500);
    }
};

/**
 * GET /users/unassigned-aes?siteId=xxx
 * Returns AEs not assigned to a specific site (for DEE dropdown)
 */
const getUnassignedAes = async (req, res) => {
    try {
        const siteId = req.query.siteId || null;
        const aes = await userService.getUnassignedAes(siteId);

        return sendSuccess(
            res,
            { aes },
            'Available AEs retrieved successfully',
        );
    } catch (error) {
        console.error('Error in getUnassignedAes:', error);
        return sendError(res, 'Failed to fetch available AEs', 500);
    }
};

module.exports = {
    getUnassignedWorkers,
    getSiteCoordinators,
    getUnassignedCoordinators,
    getMyCurrentSiteAssignment,
    promoteUser,
    demoteUser,
    getUnassignedDees,
    getUnassignedAes,
};

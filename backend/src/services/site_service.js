const prisma = require('../config/db');

/**
 * Get sites assigned to a user
 * @param {String} userId - User ID
 * @returns {Array} Array of sites
 */
const getSitesForUser = async (userId) => {
    try {
        // Get all site assignments for this user
        const siteAssignments = await prisma.siteUserAssignment.findMany({
            where: {
                user_id: userId,
            },
            include: {
                site: {
                    select: {
                        id: true,
                        name: true,
                        code: true,
                    },
                },
            },
        });

        // Extract and format site data
        const sites = siteAssignments.map((assignment) => ({
            id: assignment.site.id,
            name: assignment.site.name,
            code: assignment.site.code,
        }));

        return sites;
    } catch (error) {
        console.error('Error in getSitesForUser:', error);
        throw error;
    }
};

const assignWorkerToSite = async (siteId, workerId) => {
    try {
        // Check if worker is already assigned to ANY site
        const existingAssignment = await prisma.siteUserAssignment.findFirst({
            where: {
                user_id: workerId,
            },
            include: {
                site: {
                    select: {
                        name: true,
                    },
                },
            },
        });

        if (existingAssignment) {
            // Check if it's the same site
            if (existingAssignment.site_id === siteId) {
                throw new Error('Worker is already assigned to this site');
            } else {
                // Worker is assigned to a different site
                throw new Error(`Worker is already assigned to another site: ${existingAssignment.site.name}`);
            }
        }

        // Create new assignment
        const assignment = await prisma.siteUserAssignment.create({
            data: {
                site_id: siteId,
                user_id: workerId,
                assigned_role: 'worker',
            },
            include: {
                user: {
                    select: {
                        id: true,
                        full_name: true,
                        role: true,
                    },
                },
                site: {
                    select: {
                        id: true,
                        name: true,
                        code: true,
                    },
                },
            },
        });

        return assignment;
    } catch (error) {
        console.error('Error in assignWorkerToSite:', error);
        throw error;
    }
};

/**
 * Remove a worker from a site (delete assignment)
 * @param {String} siteId - Site ID
 * @param {String} workerId - Worker/User ID
 * @returns {Object} Deleted assignment
 */
const removeWorkerFromSite = async (siteId, workerId) => {
    try {
        // Find the assignment
        const assignment = await prisma.siteUserAssignment.findFirst({
            where: {
                site_id: siteId,
                user_id: workerId,
            },
        });

        if (!assignment) {
            throw new Error('Worker is not assigned to this site');
        }

        // Block removal if this is the last coordinator on the site
        if (assignment.assigned_role === 'sitecoordinator') {
            const coordinatorCount = await prisma.siteUserAssignment.count({
                where: {
                    site_id: siteId,
                    assigned_role: 'sitecoordinator',
                },
            });

            if (coordinatorCount <= 1) {
                throw new Error('Cannot remove: this site requires at least one coordinator. Assign another coordinator first.');
            }
        }

        // Delete the assignment
        await prisma.siteUserAssignment.delete({
            where: {
                id: assignment.id,
            },
        });

        return { success: true, message: 'Worker removed from site successfully' };
    } catch (error) {
        console.error('Error in removeWorkerFromSite:', error);
        throw error;
    }
};

/**
 * Get all sites (admin only) - returns full site details including is_active
 * @returns {Array} Array of all sites
 */
const getAllSites = async () => {
    try {
        const sites = await prisma.site.findMany({
            select: {
                id: true,
                name: true,
                code: true,
                address: true,
                latitude: true,
                longitude: true,
                is_active: true,
                created_at: true,
            },
            orderBy: {
                created_at: 'desc',
            },
        });

        return sites;
    } catch (error) {
        console.error('Error in getAllSites:', error);
        throw error;
    }
};

/**
 * Create a new site (admin only)
 * @param {Object} siteData - Site data (code, name, address, latitude, longitude)
 * @returns {Object} Created site
 */
const createSite = async (siteData) => {
    try {
        const { code, name, address, latitude, longitude } = siteData;

        // Check if site code already exists
        if (code) {
            const existingSite = await prisma.site.findUnique({
                where: { code },
            });

            if (existingSite) {
                throw new Error('Site code already exists');
            }
        }

        // Create site
        const site = await prisma.site.create({
            data: {
                code: code || null,
                name: name.trim(),
                address: address?.trim() || null,
                latitude: latitude ? parseFloat(latitude) : null,
                longitude: longitude ? parseFloat(longitude) : null,
            },
        });

        return {
            id: site.id,
            code: site.code,
            name: site.name,
            address: site.address,
            latitude: site.latitude,
            longitude: site.longitude,
            is_active: site.is_active,
            created_at: site.created_at,
        };
    } catch (error) {
        console.error('Error in createSite:', error);
        throw error;
    }
};

/**
 * Update site active/inactive status
 * @param {String} siteId - Site ID
 * @param {Boolean} isActive - New active status
 * @returns {Object} Updated site
 */
const updateSiteStatus = async (siteId, isActive) => {
    try {
        const site = await prisma.site.findUnique({
            where: { id: siteId },
        });

        if (!site) {
            throw new Error('Site not found');
        }

        // When deactivating a site, unassign all workers and coordinators
        if (!isActive) {
            await prisma.siteUserAssignment.deleteMany({
                where: { site_id: siteId },
            });
        }

        const updatedSite = await prisma.site.update({
            where: { id: siteId },
            data: { is_active: isActive },
            select: {
                id: true,
                name: true,
                code: true,
                is_active: true,
            },
        });

        return updatedSite;
    } catch (error) {
        console.error('Error in updateSiteStatus:', error);
        throw error;
    }
};

/**
 * Get all sites that don't have a site coordinator assigned
 * @returns {Array} Array of sites without coordinators
 */
const getSitesWithoutCoordinator = async () => {
    try {
        // Get all sites
        const allSites = await prisma.site.findMany({
            select: {
                id: true,
                name: true,
                code: true,
            },
        });

        // For each site, check if it has a coordinator assigned
        const sitesWithoutCoordinator = [];

        for (const site of allSites) {
            const coordinatorAssignment = await prisma.siteUserAssignment.findFirst({
                where: {
                    site_id: site.id,
                    assigned_role: 'sitecoordinator',
                },
            });

            if (!coordinatorAssignment) {
                sitesWithoutCoordinator.push(site);
            }
        }

        return sitesWithoutCoordinator;
    } catch (error) {
        console.error('Error in getSitesWithoutCoordinator:', error);
        throw error;
    }
};

/**
 * Assign a site coordinator to a site
 * Task 4: Enforces exclusive assignment - clears any previous assignment first
 * @param {String} siteId - Site ID
 * @param {String} coordinatorId - Coordinator/User ID
 * @returns {Object} Created assignment
 */
const assignCoordinatorToSite = async (siteId, coordinatorId) => {
    try {
        // Check if coordinator is already assigned to another site
        const existingAssignment = await prisma.siteUserAssignment.findFirst({
            where: {
                user_id: coordinatorId,
                assigned_role: 'sitecoordinator',
            },
            include: {
                site: {
                    select: { name: true },
                },
            },
        });

        if (existingAssignment) {
            if (existingAssignment.site_id === siteId) {
                throw new Error('Coordinator is already assigned to this site');
            }
            throw new Error(`Coordinator is already assigned to site: ${existingAssignment.site.name}. Please unassign them first.`);
        }

        // Create new assignment
        const assignment = await prisma.siteUserAssignment.create({
            data: {
                site_id: siteId,
                user_id: coordinatorId,
                assigned_role: 'sitecoordinator',
            },
            include: {
                user: {
                    select: {
                        id: true,
                        full_name: true,
                        role: true,
                    },
                },
                site: {
                    select: {
                        id: true,
                        name: true,
                        code: true,
                    },
                },
            },
        });

        return assignment;
    } catch (error) {
        console.error('Error in assignCoordinatorToSite:', error);
        throw error;
    }
};

module.exports = {
    getSitesForUser,
    getAllSites,
    assignWorkerToSite,
    removeWorkerFromSite,
    createSite,
    updateSiteStatus,
    getSitesWithoutCoordinator,
    assignCoordinatorToSite,
};

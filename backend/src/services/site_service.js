const prisma = require('../config/db');

/**
 * Get sites assigned to a user (worker/site_coordinator via SiteUserAssignment)
 * @param {String} userId - User ID
 * @returns {Array} Array of sites
 */
const getSitesForUser = async (userId) => {
    try {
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

/**
 * Get sites created by a specific EE (Creator-Owner rule)
 * @param {String} eeId - EE User ID
 * @returns {Array} Sites created by this EE
 */
const getSitesForEE = async (eeId) => {
    try {
        const sites = await prisma.site.findMany({
            where: { created_by_ee_id: eeId },
            select: {
                id: true,
                name: true,
                code: true,
                address: true,
                latitude: true,
                longitude: true,
                is_active: true,
                created_at: true,
                created_by_ee_id: true,
            },
            orderBy: { created_at: 'desc' },
        });
        return sites;
    } catch (error) {
        console.error('Error in getSitesForEE:', error);
        throw error;
    }
};

/**
 * Get sites assigned to a DEE via SiteDeeMap
 * @param {String} deeId - DEE User ID
 * @returns {Array} Sites assigned to this DEE
 */
const getSitesForDEE = async (deeId) => {
    try {
        const mappings = await prisma.siteDeeMap.findMany({
            where: { dee_id: deeId },
            include: {
                site: {
                    select: {
                        id: true,
                        name: true,
                        code: true,
                        address: true,
                        is_active: true,
                        created_at: true,
                        created_by_ee_id: true,
                    },
                },
            },
        });
        return mappings.map((m) => m.site);
    } catch (error) {
        console.error('Error in getSitesForDEE:', error);
        throw error;
    }
};

/**
 * Get sites assigned to an AE via SiteAeMap
 * @param {String} aeId - AE User ID
 * @returns {Array} Sites assigned to this AE
 */
const getSitesForAE = async (aeId) => {
    try {
        const mappings = await prisma.siteAeMap.findMany({
            where: { ae_id: aeId },
            include: {
                site: {
                    select: {
                        id: true,
                        name: true,
                        code: true,
                        address: true,
                        is_active: true,
                        created_at: true,
                    },
                },
            },
        });
        return mappings.map((m) => m.site);
    } catch (error) {
        console.error('Error in getSitesForAE:', error);
        throw error;
    }
};

/**
 * Get ALL sites (for SE global read-only access and admin)
 * @returns {Array} All sites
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
                created_by_ee_id: true,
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
 * Create a new site
 * @param {Object} siteData - Site data (code, name, address, latitude, longitude)
 * @param {String|null} createdByEeId - EE user ID (null for admin-created sites)
 * @returns {Object} Created site
 */
const createSite = async (siteData, createdByEeId = null) => {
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
                created_by_ee_id: createdByEeId || null,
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
            created_by_ee_id: site.created_by_ee_id,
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
 * @param {String|null} userId - The user performing the update (for ownership validation)
 * @param {String|null} userRole - Role of the user performing the update
 * @returns {Object} Updated site
 */
const updateSiteStatus = async (siteId, isActive, userId = null, userRole = null) => {
    try {
        const site = await prisma.site.findUnique({
            where: { id: siteId },
        });

        if (!site) {
            throw new Error('Site not found');
        }

        // EE can only update sites they created
        if (userRole === 'ee' && site.created_by_ee_id !== userId) {
            throw new Error('You can only update sites you created');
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
            if (existingAssignment.site_id === siteId) {
                throw new Error('Worker is already assigned to this site');
            } else {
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
 * Get all sites that don't have a site coordinator assigned
 * @returns {Array} Array of sites without coordinators
 */
const getSitesWithoutCoordinator = async () => {
    try {
        const allSites = await prisma.site.findMany({
            select: {
                id: true,
                name: true,
                code: true,
            },
        });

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
 * Enforces exclusive assignment — a coordinator can only be on one site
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

/**
 * Assign a DEE to a site (EE only — must own the site)
 * @param {String} siteId - Site ID
 * @param {String} deeId - DEE User ID
 * @param {String} eeId - EE User ID (the assigner)
 * @returns {Object} Created mapping
 */
const assignDeeToSite = async (siteId, deeId, eeId) => {
    try {
        // Verify EE owns the site
        const site = await prisma.site.findUnique({
            where: { id: siteId },
        });

        if (!site) {
            throw new Error('Site not found');
        }

        if (site.created_by_ee_id !== eeId) {
            throw new Error('You can only assign DEEs to sites you created');
        }

        // Verify target user is actually a DEE
        const deeUser = await prisma.users.findUnique({
            where: { id: deeId },
            select: { role: true, full_name: true },
        });

        if (!deeUser || deeUser.role !== 'dee') {
            throw new Error('Selected user is not a Deputy Execution Engineer');
        }

        // Check if DEE is already assigned to this site
        const existing = await prisma.siteDeeMap.findUnique({
            where: {
                site_id_dee_id: { site_id: siteId, dee_id: deeId },
            },
        });

        if (existing) {
            throw new Error('DEE is already assigned to this site');
        }

        const mapping = await prisma.siteDeeMap.create({
            data: {
                site_id: siteId,
                dee_id: deeId,
                assigned_by_ee_id: eeId,
            },
            include: {
                dee: {
                    select: { id: true, full_name: true, role: true },
                },
                site: {
                    select: { id: true, name: true, code: true },
                },
            },
        });

        return mapping;
    } catch (error) {
        console.error('Error in assignDeeToSite:', error);
        throw error;
    }
};

/**
 * Remove a DEE from a site
 * @param {String} siteId - Site ID
 * @param {String} deeId - DEE User ID
 * @param {String} eeId - EE requesting the removal (must own the site)
 */
const removeDeeFromSite = async (siteId, deeId, eeId) => {
    try {
        const site = await prisma.site.findUnique({ where: { id: siteId } });
        if (!site) throw new Error('Site not found');
        if (site.created_by_ee_id !== eeId) {
            throw new Error('You can only manage DEEs on sites you created');
        }

        const mapping = await prisma.siteDeeMap.findUnique({
            where: { site_id_dee_id: { site_id: siteId, dee_id: deeId } },
        });
        if (!mapping) throw new Error('DEE is not assigned to this site');

        await prisma.siteDeeMap.delete({ where: { id: mapping.id } });
        return { success: true, message: 'DEE removed from site successfully' };
    } catch (error) {
        console.error('Error in removeDeeFromSite:', error);
        throw error;
    }
};

/**
 * Assign an AE to a site (DEE only — must be assigned to the site)
 * @param {String} siteId - Site ID
 * @param {String} aeId - AE User ID
 * @param {String} deeId - DEE User ID (the assigner)
 * @returns {Object} Created mapping
 */
const assignAeToSite = async (siteId, aeId, deeId) => {
    try {
        // Verify DEE is assigned to this site
        const deeMapping = await prisma.siteDeeMap.findUnique({
            where: {
                site_id_dee_id: { site_id: siteId, dee_id: deeId },
            },
        });

        if (!deeMapping) {
            throw new Error('You are not assigned to this site');
        }

        // Verify target user is actually an AE
        const aeUser = await prisma.users.findUnique({
            where: { id: aeId },
            select: { role: true, full_name: true },
        });

        if (!aeUser || aeUser.role !== 'ae') {
            throw new Error('Selected user is not an Assistant Engineer');
        }

        // Check if AE is already assigned to this site
        const existing = await prisma.siteAeMap.findUnique({
            where: {
                site_id_ae_id: { site_id: siteId, ae_id: aeId },
            },
        });

        if (existing) {
            throw new Error('AE is already assigned to this site');
        }

        const mapping = await prisma.siteAeMap.create({
            data: {
                site_id: siteId,
                ae_id: aeId,
                assigned_by_dee_id: deeId,
            },
            include: {
                ae: {
                    select: { id: true, full_name: true, role: true },
                },
                site: {
                    select: { id: true, name: true, code: true },
                },
            },
        });

        return mapping;
    } catch (error) {
        console.error('Error in assignAeToSite:', error);
        throw error;
    }
};

/**
 * Remove an AE from a site
 * @param {String} siteId - Site ID
 * @param {String} aeId - AE User ID
 * @param {String} deeId - DEE requesting the removal (must be assigned to the site)
 */
const removeAeFromSite = async (siteId, aeId, deeId) => {
    try {
        const deeMapping = await prisma.siteDeeMap.findUnique({
            where: { site_id_dee_id: { site_id: siteId, dee_id: deeId } },
        });
        if (!deeMapping) throw new Error('You are not assigned to this site');

        const mapping = await prisma.siteAeMap.findUnique({
            where: { site_id_ae_id: { site_id: siteId, ae_id: aeId } },
        });
        if (!mapping) throw new Error('AE is not assigned to this site');

        await prisma.siteAeMap.delete({ where: { id: mapping.id } });
        return { success: true, message: 'AE removed from site successfully' };
    } catch (error) {
        console.error('Error in removeAeFromSite:', error);
        throw error;
    }
};

/**
 * Get DEEs assigned to a specific site
 * @param {String} siteId
 * @returns {Array}
 */
const getDeesForSite = async (siteId) => {
    try {
        const mappings = await prisma.siteDeeMap.findMany({
            where: { site_id: siteId },
            include: {
                dee: {
                    select: { id: true, full_name: true, mobile_number: true, role: true },
                },
            },
        });
        return mappings.map((m) => m.dee);
    } catch (error) {
        console.error('Error in getDeesForSite:', error);
        throw error;
    }
};

/**
 * Get AEs assigned to a specific site
 * @param {String} siteId
 * @returns {Array}
 */
const getAesForSite = async (siteId) => {
    try {
        const mappings = await prisma.siteAeMap.findMany({
            where: { site_id: siteId },
            include: {
                ae: {
                    select: { id: true, full_name: true, mobile_number: true, role: true },
                },
            },
        });
        return mappings.map((m) => m.ae);
    } catch (error) {
        console.error('Error in getAesForSite:', error);
        throw error;
    }
};

module.exports = {
    getSitesForUser,
    getSitesForEE,
    getSitesForDEE,
    getSitesForAE,
    getAllSites,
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

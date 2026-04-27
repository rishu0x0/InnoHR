const prisma = require('../src/config/db');
const bcrypt = require('bcrypt');

const seedAdmin = async () => {
  try {
    // Dummy admin credentials
    const adminData = {
      mobile_number: '9999999999',
      country_code: '+91',
      full_name: 'Admin User',
      email: 'admin@innohhr.com',
      role: 'admin',
      password: 'Admin@123', // Raw password to display to user
    };

    // Check if admin already exists
    const existingAdmin = await prisma.users.findFirst({
      where: { mobile_number: adminData.mobile_number },
    });

    if (existingAdmin) {
      console.log('✓ Admin user already exists');
      console.log('\n📱 Admin Credentials:');
      console.log('────────────────────────────────────────');
      console.log(`Mobile Number: ${existingAdmin.mobile_number}`);
      console.log(`Country Code: ${existingAdmin.country_code}`);
      console.log(`Email: ${existingAdmin.email}`);
      console.log(`Role: ${existingAdmin.role}`);
      console.log('────────────────────────────────────────');
      await prisma.$disconnect();
      return;
    }

    // Hash password
    const saltRounds = 10;
    const passwordHash = await bcrypt.hash(adminData.password, saltRounds);

    // Create admin user
    const admin = await prisma.users.create({
      data: {
        mobile_number: adminData.mobile_number,
        country_code: adminData.country_code,
        full_name: adminData.full_name,
        email: adminData.email,
        password_hash: passwordHash,
        role: adminData.role,
        email_verified: true,
      },
    });

    console.log('✓ Admin user created successfully\n');
    console.log('📱 Admin Credentials:');
    console.log('────────────────────────────────────────');
    console.log(`Mobile Number: ${adminData.mobile_number}`);
    console.log(`Country Code: ${adminData.country_code}`);
    console.log(`Password: ${adminData.password}`);
    console.log(`Email: ${adminData.email}`);
    console.log(`Role: ${adminData.role}`);
    console.log('────────────────────────────────────────\n');
    console.log('🔒 Keep these credentials safe!');
    console.log('💡 You can use the admin APIs with this account\n');

  } catch (error) {
    console.error('Error seeding admin user:', error);
    process.exit(1);
  } finally {
    await prisma.$disconnect();
  }
};

seedAdmin();

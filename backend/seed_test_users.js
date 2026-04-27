/**
 * Seed script: Truncate all data and insert test users.
 * Run: node seed_test_users.js
 */
const { PrismaClient } = require('@prisma/client');
const bcrypt = require('bcrypt');

const prisma = new PrismaClient();
const SALT_ROUNDS = 10;
const DEFAULT_PASSWORD = 'test1234';

async function main() {
  console.log('🗑️  Truncating all data...');

  // Truncate in correct FK order
  await prisma.$executeRawUnsafe(`TRUNCATE TABLE "site_ae_map" CASCADE`);
  await prisma.$executeRawUnsafe(`TRUNCATE TABLE "site_dee_map" CASCADE`);
  await prisma.$executeRawUnsafe(`TRUNCATE TABLE "site_user_assignments" CASCADE`);
  await prisma.$executeRawUnsafe(`TRUNCATE TABLE "attendance_stg" CASCADE`);
  await prisma.$executeRawUnsafe(`TRUNCATE TABLE "attendance" CASCADE`);
  await prisma.$executeRawUnsafe(`TRUNCATE TABLE "announcements" CASCADE`);
  await prisma.$executeRawUnsafe(`TRUNCATE TABLE "user_documents" CASCADE`);
  await prisma.$executeRawUnsafe(`TRUNCATE TABLE "email_otps" CASCADE`);
  await prisma.$executeRawUnsafe(`TRUNCATE TABLE "mobile_otps" CASCADE`);
  await prisma.$executeRawUnsafe(`TRUNCATE TABLE "sites" CASCADE`);
  await prisma.$executeRawUnsafe(`TRUNCATE TABLE "users" CASCADE`);

  console.log('✅ All tables truncated.\n');

  const passwordHash = await bcrypt.hash(DEFAULT_PASSWORD, SALT_ROUNDS);

  // ─── 5 Execution Engineers ───
  const ees = [];
  for (let i = 1; i <= 5; i++) {
    ees.push({
      mobile_number: `70000000${String(i).padStart(2, '0')}`,
      country_code: '+91',
      password_hash: passwordHash,
      full_name: `EE Officer ${i}`,
      role: 'ee',
      designation: 'ee',
      office: `PWD Division-${i}`,
    });
  }

  // ─── 10 Deputy Execution Engineers ───
  const dees = [];
  for (let i = 1; i <= 10; i++) {
    dees.push({
      mobile_number: `80000000${String(i).padStart(2, '0')}`,
      country_code: '+91',
      password_hash: passwordHash,
      full_name: `DEE Officer ${i}`,
      role: 'dee',
      designation: 'dee',
      office: `PWD Sub-Division-${i}`,
    });
  }

  // ─── 20 Assistant Engineers ───
  const aes = [];
  for (let i = 1; i <= 20; i++) {
    aes.push({
      mobile_number: `90000000${String(i).padStart(2, '0')}`,
      country_code: '+91',
      password_hash: passwordHash,
      full_name: `AE Engineer ${i}`,
      role: 'ae',
      designation: 'ae',
      office: `Field Unit-${i}`,
    });
  }

  // ─── 50 Workers ───
  const workers = [];
  for (let i = 1; i <= 50; i++) {
    workers.push({
      mobile_number: `60000000${String(i).padStart(2, '0')}`,
      country_code: '+91',
      password_hash: passwordHash,
      full_name: `Worker ${i}`,
      role: 'worker',
      designation: null,
      office: null,
      aadhar_number: `${String(100000000000 + i)}`,
    });
  }

  const allUsers = [...ees, ...dees, ...aes, ...workers];

  console.log(`📝 Inserting ${allUsers.length} users...`);
  await prisma.users.createMany({ data: allUsers });
  console.log('✅ All users inserted.\n');

  // Print summary table
  console.log('═══════════════════════════════════════════════════════════════');
  console.log('  ROLE  │  MOBILE NUMBER    │  PASSWORD   │  NAME');
  console.log('════════╪═══════════════════╪═════════════╪══════════════════');

  for (const u of ees) {
    console.log(`  EE    │  ${u.mobile_number}      │  ${DEFAULT_PASSWORD}  │  ${u.full_name}`);
  }
  console.log('────────┼───────────────────┼─────────────┼──────────────────');
  for (const u of dees) {
    console.log(`  DEE   │  ${u.mobile_number}      │  ${DEFAULT_PASSWORD}  │  ${u.full_name}`);
  }
  console.log('────────┼───────────────────┼─────────────┼──────────────────');
  for (const u of aes) {
    console.log(`  AE    │  ${u.mobile_number}      │  ${DEFAULT_PASSWORD}  │  ${u.full_name}`);
  }
  console.log('────────┼───────────────────┼─────────────┼──────────────────');
  for (const u of workers) {
    console.log(`  WORKER│  ${u.mobile_number}      │  ${DEFAULT_PASSWORD}  │  ${u.full_name}`);
  }
  console.log('═══════════════════════════════════════════════════════════════');
  console.log(`\n🎉 Done! ${allUsers.length} users seeded. Password for ALL: ${DEFAULT_PASSWORD}`);
}

main()
  .catch((e) => {
    console.error('❌ Seed error:', e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());

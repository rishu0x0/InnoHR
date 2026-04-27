/*
  Warnings:

  - You are about to drop the column `punch_in_latitude` on the `attendance` table. All the data in the column will be lost.
  - You are about to drop the column `punch_in_longitude` on the `attendance` table. All the data in the column will be lost.
  - You are about to drop the column `punch_in_selfie_url` on the `attendance` table. All the data in the column will be lost.
  - You are about to drop the column `punch_in_time` on the `attendance` table. All the data in the column will be lost.
  - You are about to drop the column `punch_out_latitude` on the `attendance` table. All the data in the column will be lost.
  - You are about to drop the column `punch_out_longitude` on the `attendance` table. All the data in the column will be lost.
  - You are about to drop the column `punch_out_selfie_url` on the `attendance` table. All the data in the column will be lost.
  - You are about to drop the column `punch_out_time` on the `attendance` table. All the data in the column will be lost.
  - A unique constraint covering the columns `[email]` on the table `users` will be added. If there are existing duplicate values, this will fail.

*/
-- AlterTable
ALTER TABLE "attendance" DROP COLUMN "punch_in_latitude",
DROP COLUMN "punch_in_longitude",
DROP COLUMN "punch_in_selfie_url",
DROP COLUMN "punch_in_time",
DROP COLUMN "punch_out_latitude",
DROP COLUMN "punch_out_longitude",
DROP COLUMN "punch_out_selfie_url",
DROP COLUMN "punch_out_time",
ADD COLUMN     "first_punch_in_time" TIMESTAMP(6),
ADD COLUMN     "last_punch_out_time" TIMESTAMP(6),
ALTER COLUMN "date" SET DATA TYPE DATE;

-- AlterTable
ALTER TABLE "sites" ADD COLUMN     "created_by_ee_id" UUID,
ADD COLUMN     "is_active" BOOLEAN NOT NULL DEFAULT true;

-- AlterTable
ALTER TABLE "users" ADD COLUMN     "aadhar_number" VARCHAR(12),
ADD COLUMN     "designation" VARCHAR(10),
ADD COLUMN     "email" VARCHAR(255),
ADD COLUMN     "email_verified" BOOLEAN NOT NULL DEFAULT false,
ADD COLUMN     "office" VARCHAR(255);

-- CreateTable
CREATE TABLE "attendance_stg" (
    "id" UUID NOT NULL,
    "worker_id" UUID NOT NULL,
    "site_id" UUID,
    "punch_in_time" TIMESTAMP(6) NOT NULL,
    "punch_in_latitude" DECIMAL(10,8) NOT NULL,
    "punch_in_longitude" DECIMAL(11,8) NOT NULL,
    "punch_in_selfie_url" TEXT NOT NULL,
    "punch_out_time" TIMESTAMP(6),
    "punch_out_latitude" DECIMAL(10,8),
    "punch_out_longitude" DECIMAL(11,8),
    "punch_out_selfie_url" TEXT,
    "total_hours" DECIMAL(10,2),
    "created_at" TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(6) NOT NULL,

    CONSTRAINT "attendance_stg_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "site_dee_map" (
    "id" UUID NOT NULL,
    "site_id" UUID NOT NULL,
    "dee_id" UUID NOT NULL,
    "assigned_by_ee_id" UUID NOT NULL,
    "created_at" TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "site_dee_map_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "site_ae_map" (
    "id" UUID NOT NULL,
    "site_id" UUID NOT NULL,
    "ae_id" UUID NOT NULL,
    "assigned_by_dee_id" UUID NOT NULL,
    "created_at" TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "site_ae_map_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "user_documents" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "document_type" VARCHAR(50) NOT NULL,
    "file_name" VARCHAR(255) NOT NULL,
    "file_type" VARCHAR(100) NOT NULL,
    "file_size" INTEGER NOT NULL,
    "file_data" BYTEA NOT NULL,
    "uploaded_at" TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "user_documents_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "email_otps" (
    "id" UUID NOT NULL,
    "email" VARCHAR(255) NOT NULL,
    "otp" VARCHAR(6) NOT NULL,
    "expires_at" TIMESTAMP(6) NOT NULL,
    "is_used" BOOLEAN NOT NULL DEFAULT false,
    "created_at" TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "email_otps_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "mobile_otps" (
    "id" UUID NOT NULL,
    "country_code" VARCHAR(10) NOT NULL,
    "mobile" VARCHAR(20) NOT NULL,
    "otp" VARCHAR(6) NOT NULL,
    "expires_at" TIMESTAMP(6) NOT NULL,
    "is_used" BOOLEAN NOT NULL DEFAULT false,
    "created_at" TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "mobile_otps_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "aadhaar_otps" (
    "id" UUID NOT NULL,
    "aadhaar_number" VARCHAR(12) NOT NULL,
    "reference_id" VARCHAR(255) NOT NULL,
    "expires_at" TIMESTAMP(6) NOT NULL,
    "is_verified" BOOLEAN NOT NULL DEFAULT false,
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "created_at" TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "aadhaar_otps_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "attendance_stg_worker_id_idx" ON "attendance_stg"("worker_id");

-- CreateIndex
CREATE INDEX "attendance_stg_punch_in_time_idx" ON "attendance_stg"("punch_in_time");

-- CreateIndex
CREATE INDEX "attendance_stg_worker_id_punch_in_time_idx" ON "attendance_stg"("worker_id", "punch_in_time");

-- CreateIndex
CREATE INDEX "site_dee_map_dee_id_idx" ON "site_dee_map"("dee_id");

-- CreateIndex
CREATE UNIQUE INDEX "site_dee_map_site_id_dee_id_key" ON "site_dee_map"("site_id", "dee_id");

-- CreateIndex
CREATE INDEX "site_ae_map_ae_id_idx" ON "site_ae_map"("ae_id");

-- CreateIndex
CREATE UNIQUE INDEX "site_ae_map_site_id_ae_id_key" ON "site_ae_map"("site_id", "ae_id");

-- CreateIndex
CREATE INDEX "user_documents_user_id_idx" ON "user_documents"("user_id");

-- CreateIndex
CREATE UNIQUE INDEX "user_documents_user_id_document_type_key" ON "user_documents"("user_id", "document_type");

-- CreateIndex
CREATE INDEX "email_otps_email_idx" ON "email_otps"("email");

-- CreateIndex
CREATE INDEX "mobile_otps_country_code_mobile_idx" ON "mobile_otps"("country_code", "mobile");

-- CreateIndex
CREATE INDEX "aadhaar_otps_aadhaar_number_idx" ON "aadhaar_otps"("aadhaar_number");

-- CreateIndex
CREATE INDEX "aadhaar_otps_reference_id_idx" ON "aadhaar_otps"("reference_id");

-- CreateIndex
CREATE UNIQUE INDEX "users_email_key" ON "users"("email");

-- AddForeignKey
ALTER TABLE "attendance_stg" ADD CONSTRAINT "attendance_stg_worker_id_fkey" FOREIGN KEY ("worker_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "attendance_stg" ADD CONSTRAINT "attendance_stg_site_id_fkey" FOREIGN KEY ("site_id") REFERENCES "sites"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "sites" ADD CONSTRAINT "sites_created_by_ee_id_fkey" FOREIGN KEY ("created_by_ee_id") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "site_dee_map" ADD CONSTRAINT "site_dee_map_site_id_fkey" FOREIGN KEY ("site_id") REFERENCES "sites"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "site_dee_map" ADD CONSTRAINT "site_dee_map_dee_id_fkey" FOREIGN KEY ("dee_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "site_dee_map" ADD CONSTRAINT "site_dee_map_assigned_by_ee_id_fkey" FOREIGN KEY ("assigned_by_ee_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "site_ae_map" ADD CONSTRAINT "site_ae_map_site_id_fkey" FOREIGN KEY ("site_id") REFERENCES "sites"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "site_ae_map" ADD CONSTRAINT "site_ae_map_ae_id_fkey" FOREIGN KEY ("ae_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "site_ae_map" ADD CONSTRAINT "site_ae_map_assigned_by_dee_id_fkey" FOREIGN KEY ("assigned_by_dee_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "user_documents" ADD CONSTRAINT "user_documents_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

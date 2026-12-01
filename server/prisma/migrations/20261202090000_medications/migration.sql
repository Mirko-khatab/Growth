-- AlterTable
ALTER TABLE `tasks` ADD COLUMN `reminder_minutes` INTEGER NULL;

-- CreateTable
CREATE TABLE `medications` (
    `id` CHAR(36) NOT NULL,
    `user_id` CHAR(36) NOT NULL,
    `name` VARCHAR(120) NOT NULL,
    `dose` VARCHAR(60) NULL,
    `times` JSON NOT NULL,
    `days` JSON NOT NULL,
    `start_date` DATE NOT NULL,
    `end_date` DATE NULL,
    `notes` VARCHAR(500) NULL,
    `color` VARCHAR(9) NOT NULL DEFAULT '#46BEBC',
    `archived` BOOLEAN NOT NULL DEFAULT false,
    `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    `updated_at` DATETIME(3) NOT NULL,
    `deleted_at` DATETIME(3) NULL,

    INDEX `medications_user_id_updated_at_idx`(`user_id`, `updated_at`),
    PRIMARY KEY (`id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- CreateTable
CREATE TABLE `medication_logs` (
    `id` CHAR(36) NOT NULL,
    `medication_id` CHAR(36) NOT NULL,
    `user_id` CHAR(36) NOT NULL,
    `date` DATE NOT NULL,
    `time` CHAR(5) NOT NULL,
    `status` VARCHAR(8) NOT NULL,
    `taken_at` DATETIME(3) NULL,
    `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    `updated_at` DATETIME(3) NOT NULL,

    INDEX `medication_logs_user_id_updated_at_idx`(`user_id`, `updated_at`),
    UNIQUE INDEX `medication_logs_medication_id_date_time_key`(`medication_id`, `date`, `time`),
    PRIMARY KEY (`id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- AddForeignKey
ALTER TABLE `medications` ADD CONSTRAINT `medications_user_id_fkey` FOREIGN KEY (`user_id`) REFERENCES `users`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE `medication_logs` ADD CONSTRAINT `medication_logs_medication_id_fkey` FOREIGN KEY (`medication_id`) REFERENCES `medications`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE `medication_logs` ADD CONSTRAINT `medication_logs_user_id_fkey` FOREIGN KEY (`user_id`) REFERENCES `users`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;


-- AlterTable
ALTER TABLE `exercises` MODIFY `labels` JSON NULL;

-- AlterTable
ALTER TABLE `finance_categories` MODIFY `labels` JSON NULL;

-- AlterTable
ALTER TABLE `foods` MODIFY `labels` JSON NULL,
    MODIFY `serving` JSON NOT NULL;

-- AlterTable
ALTER TABLE `habits` MODIFY `schedule_days` JSON NULL,
    MODIFY `reminder_times` JSON NULL;

-- AlterTable
ALTER TABLE `motivation_quotes` MODIFY `text` JSON NOT NULL;

-- AlterTable
ALTER TABLE `relapse_reasons` MODIFY `labels` JSON NULL;

-- AlterTable
ALTER TABLE `tasks` MODIFY `recurrence_days` JSON NULL;

-- AlterTable
ALTER TABLE `users` MODIFY `password_hash` VARCHAR(255) NULL;

-- CreateTable
CREATE TABLE `auth_identities` (
    `id` CHAR(36) NOT NULL,
    `user_id` CHAR(36) NOT NULL,
    `provider` VARCHAR(16) NOT NULL,
    `subject` VARCHAR(255) NOT NULL,
    `email` VARCHAR(255) NULL,
    `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),

    INDEX `auth_identities_user_id_idx`(`user_id`),
    UNIQUE INDEX `auth_identities_provider_subject_key`(`provider`, `subject`),
    PRIMARY KEY (`id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- AddForeignKey
ALTER TABLE `auth_identities` ADD CONSTRAINT `auth_identities_user_id_fkey` FOREIGN KEY (`user_id`) REFERENCES `users`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;


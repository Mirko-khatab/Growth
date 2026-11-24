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
ALTER TABLE `users` ADD COLUMN `role` ENUM('user', 'admin') NOT NULL DEFAULT 'user';

-- CreateTable
CREATE TABLE `payment_requests` (
    `id` CHAR(36) NOT NULL,
    `user_id` CHAR(36) NOT NULL,
    `product_id` VARCHAR(32) NOT NULL,
    `method` VARCHAR(16) NOT NULL,
    `amount_minor` BIGINT NOT NULL,
    `currency` CHAR(3) NOT NULL,
    `reference` VARCHAR(100) NOT NULL,
    `status` ENUM('pending', 'approved', 'rejected') NOT NULL DEFAULT 'pending',
    `review_note` VARCHAR(300) NULL,
    `reviewed_by` CHAR(36) NULL,
    `reviewed_at` DATETIME(3) NULL,
    `created_at` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),

    INDEX `payment_requests_status_created_at_idx`(`status`, `created_at`),
    INDEX `payment_requests_user_id_idx`(`user_id`),
    PRIMARY KEY (`id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- CreateIndex
CREATE UNIQUE INDEX `subscriptions_provider_provider_ref_key` ON `subscriptions`(`provider`, `provider_ref`);

-- AddForeignKey
ALTER TABLE `payment_requests` ADD CONSTRAINT `payment_requests_user_id_fkey` FOREIGN KEY (`user_id`) REFERENCES `users`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;


-- AlterTable
ALTER TABLE `exercises` MODIFY `labels` JSON NULL;

-- AlterTable
ALTER TABLE `finance_categories` MODIFY `labels` JSON NULL;

-- AlterTable
ALTER TABLE `foods` MODIFY `labels` JSON NULL,
    MODIFY `serving` JSON NOT NULL;

-- AlterTable
ALTER TABLE `goals` MODIFY `color` VARCHAR(9) NOT NULL DEFAULT '#46BEBC';

-- AlterTable
ALTER TABLE `habits` MODIFY `color` VARCHAR(9) NOT NULL DEFAULT '#46BEBC',
    MODIFY `schedule_days` JSON NULL,
    MODIFY `reminder_times` JSON NULL;

-- AlterTable
ALTER TABLE `motivation_quotes` MODIFY `text` JSON NOT NULL;

-- AlterTable
ALTER TABLE `relapse_reasons` MODIFY `labels` JSON NULL;

-- AlterTable
ALTER TABLE `tasks` MODIFY `recurrence_days` JSON NULL;

-- AlterTable
ALTER TABLE `wallets` MODIFY `color` VARCHAR(9) NOT NULL DEFAULT '#46BEBC';


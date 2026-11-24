import { Router } from 'express';
import { z } from 'zod';
import { db, type Db } from '../../core/db';
import { handle, ok } from '../../core/http';
import { translate, type Translations } from '../../core/locale';
import { requireAuth } from '../auth/auth.middleware';

const QuotesQuery = z.object({ audience: z.enum(['build', 'quit']).optional() });

/** /v1/motivation — the app caches these and rotates them through scheduled reminders. */
export function motivationRoutes(prisma: Db = db): Router {
  const router = Router();
  router.use(requireAuth);

  router.get(
    '/quotes',
    handle({ query: QuotesQuery }, async (req, res) => {
      const { audience } = req.valid.query;
      const quotes = await prisma.motivationQuote.findMany({
        where: audience ? { audience: { in: ['any', audience] } } : {},
        orderBy: { id: 'asc' },
      });
      ok(
        res,
        quotes.map((q) => ({
          id: q.id,
          audience: q.audience,
          text: translate(q.text as Translations, req.locale),
          author: q.author,
        })),
      );
    }),
  );

  return router;
}

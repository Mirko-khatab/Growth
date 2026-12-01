import { Router } from 'express';
import { z } from 'zod';
import { db, type Db } from '../../core/db';
import { handle, ok } from '../../core/http';
import { translate, type Translations } from '../../core/locale';

const QuotesQuery = z.object({ audience: z.enum(['build', 'quit']).optional() });

/** /v1/motivation — the app caches these and rotates them through scheduled reminders. */
export function motivationRoutes(prisma: Db = db): Router {
  // public: the quotes are the same for everyone, and guests (no account) get reminders too
  const router = Router();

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

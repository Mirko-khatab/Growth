import { Router, type Response } from 'express';
import { z } from 'zod';
import { created, handle, ok } from '../../core/http';
import { currentUserId, requireAuth } from '../auth/auth.middleware';
import {
  ActivityBody,
  ApplyPlanBody,
  CreateFoodBody,
  DateParams,
  DayQuery,
  IdParams,
  LogBody,
  PlanBody,
  SummaryQuery,
  TargetsBody,
  UpdateLogBody,
  WaterBody,
  WeightBody,
  WeightQuery,
} from './nutrition.schemas';
import type { NutritionService } from './nutrition.service';

/** /v1/nutrition */
export function nutritionRoutes(nutrition: NutritionService): Router {
  const router = Router();
  router.use(requireAuth);
  const noContent = (res: Response) => res.status(204).end();

  router.get(
    '/day',
    handle({ query: DayQuery }, async (req, res) => {
      ok(res, await nutrition.day(currentUserId(req), req.valid.query.date));
    }),
  );
  router.get(
    '/summary',
    handle({ query: SummaryQuery }, async (req, res) => {
      ok(res, await nutrition.summary(currentUserId(req), req.valid.query.from, req.valid.query.to));
    }),
  );

  // ── foods ──
  router.get(
    '/foods',
    handle({ query: z.object({ q: z.string().max(100).optional() }) }, async (req, res) => {
      ok(res, await nutrition.listFoods(currentUserId(req), req.valid.query.q, req.locale));
    }),
  );
  router.post(
    '/foods',
    handle({ body: CreateFoodBody }, async (req, res) => {
      created(res, await nutrition.createFood(currentUserId(req), req.valid.body, req.locale));
    }),
  );
  router.delete(
    '/foods/:id',
    handle({ params: IdParams }, async (req, res) => {
      await nutrition.deleteFood(currentUserId(req), req.valid.params.id);
      noContent(res);
    }),
  );

  // ── food log ──
  router.post(
    '/log',
    handle({ body: LogBody }, async (req, res) => {
      created(res, await nutrition.log(currentUserId(req), req.valid.body, req.locale));
    }),
  );
  router.patch(
    '/log/:id',
    handle({ params: IdParams, body: UpdateLogBody }, async (req, res) => {
      ok(res, await nutrition.updateLog(currentUserId(req), req.valid.params.id, req.valid.body));
    }),
  );
  router.delete(
    '/log/:id',
    handle({ params: IdParams }, async (req, res) => {
      await nutrition.deleteLog(currentUserId(req), req.valid.params.id);
      noContent(res);
    }),
  );

  // ── targets & meal plan ──
  router.get(
    '/targets',
    handle({}, async (req, res) => {
      ok(res, await nutrition.targets(currentUserId(req)));
    }),
  );
  router.put(
    '/targets',
    handle({ body: TargetsBody }, async (req, res) => {
      ok(res, await nutrition.setTargets(currentUserId(req), req.valid.body));
    }),
  );
  router.get(
    '/plan',
    handle({}, async (req, res) => {
      ok(res, await nutrition.plan(currentUserId(req), req.locale));
    }),
  );
  router.put(
    '/plan',
    handle({ body: PlanBody }, async (req, res) => {
      ok(res, await nutrition.setPlan(currentUserId(req), req.valid.body.items, req.locale));
    }),
  );
  router.post(
    '/plan/apply',
    handle({ body: ApplyPlanBody }, async (req, res) => {
      ok(res, await nutrition.applyPlan(currentUserId(req), req.valid.body.date, req.locale));
    }),
  );

  // ── activity & body weight ──
  router.put(
    '/activity/:date',
    handle({ params: DateParams, body: ActivityBody }, async (req, res) => {
      ok(res, await nutrition.setActivity(currentUserId(req), req.valid.params.date, req.valid.body));
    }),
  );
  router.post(
    '/activity/:date/water',
    handle({ params: DateParams, body: WaterBody }, async (req, res) => {
      ok(res, await nutrition.addWater(currentUserId(req), req.valid.params.date, req.valid.body.ml));
    }),
  );
  router.get(
    '/weight',
    handle({ query: WeightQuery }, async (req, res) => {
      ok(res, await nutrition.weights(currentUserId(req), req.valid.query.from, req.valid.query.to));
    }),
  );
  router.put(
    '/weight/:date',
    handle({ params: DateParams, body: WeightBody }, async (req, res) => {
      const { weightKg, bodyFatPct } = req.valid.body;
      ok(res, await nutrition.setWeight(currentUserId(req), req.valid.params.date, weightKg, bodyFatPct));
    }),
  );
  router.delete(
    '/weight/:date',
    handle({ params: DateParams }, async (req, res) => {
      await nutrition.deleteWeight(currentUserId(req), req.valid.params.date);
      noContent(res);
    }),
  );

  return router;
}

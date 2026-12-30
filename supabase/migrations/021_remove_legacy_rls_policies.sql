-- Remove permissive policies left behind by migration 002.
-- Migration 016 used the 004 policy names, so these older policies survived
-- and were OR-combined with the stricter policies. DROP POLICY is idempotent.
begin;
drop policy if exists clubs_manage_staff on public.clubs;
drop policy if exists athletes_manage_staff on public.athletes;
drop policy if exists categories_manage_staff on public.tournament_categories;
drop policy if exists brackets_manage_staff on public.brackets;
drop policy if exists matches_manage_staff on public.bracket_matches;
commit;

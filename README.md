# 🎓 AdaptiveLearn — Multi-University Adaptive Learning & Assessment SaaS

**Student:** Emiola Olaoluwa Damilare (E049172) · **Supervisor:** Mr S. O. Titiloye
**Stack:** SvelteKit + JavaScript · **Supabase** (Auth + PostgreSQL + Row Level Security) · Jasmine · Vercel

AdaptiveLearn is a multi-tenant university platform. Each university is an isolated workspace with its own
departments, staff, students, courses, topics, questions and attempt history. The adaptive learning engine —
lecturer-controlled topic status, eligibility gating, mastery tracking and weak-topic recommendations — is
unchanged, but it now runs **inside each tenant** and is enforced by the database, not the browser.

This README is the complete setup and presentation guide. Follow it in order.

---

## Table of contents

1. [Roles and what each one can do](#1-roles-and-what-each-one-can-do)
2. [How multi-tenancy and security work](#2-how-multi-tenancy-and-security-work)
3. [Install and run locally](#3-install-and-run-locally)
4. [Create the Supabase project](#4-create-the-supabase-project)
5. [Set up the database (SQL order)](#5-set-up-the-database-sql-order)
6. [Demo accounts and demo data](#6-demo-accounts-and-demo-data)
7. [The full SaaS walkthrough](#7-the-full-saas-walkthrough)
8. [Invitations explained](#8-invitations-explained)
9. [Course visibility rule](#9-course-visibility-rule)
10. [The adaptive engine](#10-the-adaptive-engine)
11. [Timed graded assessments](#11-timed-graded-assessments)
12. [Automated tests and database checks](#12-automated-tests-and-database-checks)
13. [Deploy to Vercel](#13-deploy-to-vercel)
14. [Presentation script](#14-presentation-script)
15. [Before the presentation checklist](#15-before-the-presentation-checklist)
16. [Troubleshooting](#16-troubleshooting)
17. [Project structure](#17-project-structure)

---

## 1. Roles and what each one can do

There are four roles. Three belong to a university; one belongs to the platform.

| Role | Where it comes from | What it can do |
|---|---|---|
| **Platform super administrator** | `profiles.is_platform_admin = true` | Review university applications, approve / reject / suspend / reactivate universities, see platform-wide statistics, and issue the first administrator invitation for a university. Can also administer its own university workspace. |
| **University administrator** | `university_memberships.role = 'university_admin'` | Run one university: invite lecturers and students, manage members, departments, courses and lecturer assignments, and use all lecturer tools. |
| **Lecturer** | `university_memberships.role = 'lecturer'` | Create and manage own courses and topics, maintain the question bank, build timed assessments, control topic status, view analytics for own courses. |
| **Student** | `university_memberships.role = 'student'` | Enrol in lecturer-owned courses, take daily challenges and timed assessments, review scores and feedback, and view personal performance and recommendations. Cannot see other universities or any orphan course. |

Access is never granted by the public sign-up form alone:

- Students and lecturers can only join with a **university-issued invitation code**.
- Universities apply publicly; the **platform administrator** approves the application.
- Approval generates a **one-time administrator invitation**, which is the only way the first university
  administrator gets in.

---

## 2. How multi-tenancy and security work

One Supabase project and one PostgreSQL database host every university. Isolation comes from data, not from
separate deployments:

- Every tenant-owned row carries a `university_id` (departments, courses, topics, questions, enrolments,
  attempts, invitations).
- `university_memberships` links a user to a university with a role and a status
  (`active`, `suspended`, `removed`). `profiles` remains the global identity record.
- **Row Level Security (RLS)** on every table uses helper functions such as `current_university_id()`,
  `has_university_access()`, `is_platform_admin()`, `owns_course()` and `is_enrolled()`.
- Denormalised `university_id` values are set by **database triggers** from the parent row, never trusted from
  the client. A tampered request cannot move a row into another tenant.
- Tenant-scoped uniqueness (for example a course code per university) replaces the old global uniqueness.
- A suspended or rejected university grants no workspace access at all.
- The service-role / secret key is **never** shipped to the browser. The app uses only the publishable key, and
  privileged operations (invitation redemption, role changes, approvals) run through `security definer` RPCs.

v1 allows **one active university membership per user**. The schema keeps memberships as their own table so
multi-university membership can be added later without redesigning the data model.

---

## 3. Install and run locally

You need **Node.js 18+** and npm.

```bash
npm install
npm run dev
```

The app runs at **http://localhost:5173**.

Create `.env` from `.env.example` and fill in your Supabase values:

```env
VITE_SUPABASE_URL=https://YOUR-PROJECT-REF.supabase.co
VITE_SUPABASE_ANON_KEY=YOUR-ANON-OR-PUBLISHABLE-KEY
```

Use the **anon / publishable** key only. Never put the `service_role` / secret key in this file, in Vercel, or
anywhere in browser code.

---

## 4. Create the Supabase project

1. Go to **https://supabase.com/dashboard** → **New project**.
2. Choose a name, a strong database password and the closest region.
3. **Authentication → Sign In / Providers → Email → turn “Confirm email” OFF** (needed for instant demo logins).
4. **Project Settings → API** (or **Connect**) → copy:
   - **Project URL**
   - **anon / publishable key**

---

## 5. Set up the database (SQL order)

Open **SQL Editor → New query**, paste a whole file from `supabase/`, and press **Run**. Run them in this exact
order:

| Order | File | Purpose |
|---|---|---|
| 1 | `supabase/01_schema.sql` | Base tables and types |
| 2 | `supabase/02_security_rls.sql` | Base RLS and helper policies |
| 3 | `supabase/03_functions.sql` | Eligibility, scoring, adaptive engine, analytics |
| 4 | `supabase/07_saas_migration.sql` | **Multi-tenant layer**: universities, memberships, invitations, tenant columns, tenant RLS, approval and invitation RPCs, tenant-scoped engine |
| 5 | Create the three demo auth accounts (step 6) | Auth users must exist before they can be promoted |
| 6 | `supabase/04_promote_demo_users.sql` | Marks `admin@demo.com` as platform administrator and creates the three demo memberships |
| 7 | `supabase/05_seed_demo_data.sql` | Demo departments, courses, topics, questions, enrolments and attempt history, stamped with the demo `university_id` |
| 8 | `supabase/09_academic_structure.sql` | **Academic structure and course lifecycle**: faculties, programmes, sessions, per-university matric/staff IDs, course publish/registration flags, answer-review permission, lecturer feedback, invitation details and the new RPCs |
| 9 | `supabase/10_learning_content.sql` | **Lessons and materials** attached to courses and topics, with student visibility limited to published lessons in published courses they are enrolled in |
| 10 | `supabase/11_assessments.sql` | **Timed graded assessments**: assessment windows, question selection, one attempt per student, auto-scoring, locked papers, and answer review gated by the closing time |

> **Important:** `07_saas_migration.sql` creates tables, policies and functions, so it must be run in the SQL
> Editor with a privileged connection. The browser publishable key cannot apply it.

> **Upgrading an existing database?** Run `09`, `10` and then `11` once. All three are idempotent. `09` publishes
> any courses that already exist, creates one current academic session per tenant, and backfills programme and
> level data where it can; `10` depends on tables and helpers created by `09`, and `11` depends on `10` plus the
> `questions` table. To start from scratch, run the whole list in order (the demo seed runs before `09` so that its
> courses are published by the backfill).

> **Already ran the old `07`?** If creating an invitation fails with
> `function gen_random_bytes(integer) does not exist` (or the next error mentions `digest`), run
> `supabase/08_fix_invite_functions.sql` once. It replaces four functions with versions that use core
> PostgreSQL `gen_random_uuid()` and `sha256()` instead of pgcrypto, which Supabase keeps in the
> `extensions` schema. Fresh installs do not need this file — `07` already contains the fix.

`00_reset_database.sql` wipes everything (including the SaaS tables, functions and enum types) if you want to
start again. After a reset, repeat steps 1–4 and then the demo steps.

---

## 6. Demo accounts and demo data

The invitation-only rule means you cannot create the demo accounts through the public forms on a brand-new
database — there is not yet an administrator to issue the codes. Create the three auth users directly in the
Supabase dashboard, then promote them:

1. Supabase → **Authentication → Users → Add user → Create new user**. Repeat for each row below. Tick
   **Auto Confirm User** (or leave e-mail confirmation off).
2. Run `supabase/04_promote_demo_users.sql`.
3. Run `supabase/05_seed_demo_data.sql`.

| Role | E-mail | Password | Workspace |
|---|---|---|---|
| Platform administrator + university administrator | `admin@demo.com` | `admin123` | `/platform` and `/admin` |
| Lecturer | `lecturer@demo.com` | `lecturer123` | `/lecturer/courses` |
| Student | `student@demo.com` | `student123` | `/student/*` and dashboard |

The `handle_new_user` trigger creates a profile for each account; `04` then attaches the three memberships to
the demo tenant and marks `admin@demo.com` as the platform administrator.

If you prefer to exercise the real invitation flow instead, approve a new university in `/platform`, copy the
one-time administrator code, and redeem it at `/activate-university` (signed out or signed in) to create the
first university administrator account.

After `05_seed_demo_data.sql` you should have:

- The **AdaptiveLearn Demo University** tenant (`adaptivelearn-demo`)
- Department **Computer Science**
- **CSC 301 Data Structures and Algorithms** and **CSC 303 Database Systems**, both owned by the demo lecturer
- 7 topics across all three statuses (some deliberately **Not Taught**)
- 29 questions with explanations
- The demo student enrolled, with several days of past attempts (streak, weak topics and analytics already show
  data)

---

## 7. The full SaaS walkthrough

This is the end-to-end flow the platform is built for. Use it in the demo.

1. **Public application** — signed out, open `/register-university` and submit a university application.
   It is stored with `status = 'pending'`; no workspace exists yet.
2. **Platform review** — sign in as `admin@demo.com` and open `/platform`. The pending university appears with
   its contact details. **Approve** it. Approval activates the tenant and returns a one-time
   **university administrator invitation code** (shown once; copy it).
   If the code is lost, use **New admin code** on the active row to issue a fresh one to the same contact
   e-mail; the earlier unused code is revoked so only the new one works.
3. **First administrator** — in a private window, open `/activate-university` and enter the administrator code.
   A signed-out visitor creates the account there; a signed-in user redeems the code against their existing
   account. The account becomes `university_admin` for that university.
4. **University setup** — as the new administrator open `/admin`:
   - **Structure** → add faculties, departments and programmes (a programme belongs to a faculty).
   - **Sessions** → add academic sessions such as 2025/2026 and mark one current per university.
   - **Courses** → create courses with code, title, programme, level and session; publish them and open or close
     registration. Students only see published courses that match their programme and level.
   - **Members** → review active members, filter by role, edit department/programme/level/staff ID, and change roles.
   - **Invitations** → create lecturer or student codes, copy them, revoke them.
   - **Reports** → registration, course and performance summaries for your university.
5. **Invite staff and students** — create a lecturer invite (optionally restricted to a course) and a student
   invite (optionally bound to an e-mail, programme and level, with an expiry and usage limit).
6. **Redeem** — lecturers use `/register/lecturer`; students use `/register/student`. The registration form
   previews the code, rejects the wrong account type, and collects staff ID or matriculation number, department,
   programme and level. Matriculation numbers are unique inside the university, and the code is validated
   server-side before the membership is created.
7. **Teach and learn** — the lecturer sets topic status and adds questions; the student only ever receives
   eligible questions from lecturer-owned courses in their own university.
8. **Suspend a tenant** — back in `/platform`, suspend the university. Its members immediately lose workspace
   access and see the no-access screen; their data remains intact.

---

## 8. Invitations explained

Only a **hash** of each invitation code is stored. The plaintext code is returned exactly once, when it is
created, and is never readable again.

Each invitation supports:

- **Role** — `student`, `lecturer` or `university_admin`
- **Email binding** — optional; if set, only that e-mail can redeem it
- **Expiry** — a number of days
- **Usage limit** — one-time or group (for example 40 uses for a class)
- **Scope** — optional department, and optional course. A course-scoped lecturer invite assigns the course; a
  course-scoped student invite enrols the student.
- **Label** — a human note such as “CSC 301 group”
- **Revocation** — an administrator can revoke it at any time

Redemption is atomic and runs server-side:

- Expired, revoked, exhausted, or wrong-e-mail codes are rejected.
- An existing active member is **never demoted** by a lower-privilege code.
- A removed member is revived in the same tenant rather than duplicated.
- An account already active in another university is rejected (one active university per user in v1).

---

## 9. Course visibility rule

Students can only see and register for courses **created or assigned by a lecturer**:

- `courses_read` RLS requires `lecturer_id is not null` for students, plus the same `university_id`.
- Enrolment inserts require a lecturer-owned course in the student's own university.
- Orphan courses (no lecturer) stay visible to university administrators so they can assign a lecturer, but are
  hidden from students.

This closes the loophole where a student could register for a course that no lecturer had set up.

---

## 10. The adaptive engine

The engine is preserved from the single-university version and is now tenant-scoped.

For each topic, the system looks at the student's 20 most recent attempts **within the tenant** and computes a
smoothed accuracy:

```text
accuracy = (correct + 1) / (attempts + 2)
weight   = 1 + 4 × (1 − accuracy)
```

Weak or unseen topics (weight up to 5) are selected more often than mastered topics (weight close to 1).
Questions are drawn by weighted random sampling **after** the eligibility filter:

```text
topic.status IN ('current', 'taught')
```

Mastery bands: **Weak** < 60 %, **Developing** 60–79 %, **Mastered** ≥ 80 %.

The daily challenge, scoring, append-only attempts and analytics all run through `security definer` functions
(`get_daily_challenge`, `submit_answer`, `my_stats`, `my_topic_performance`, `lecturer_*`), so the rules cannot
be bypassed from the browser.

---

## 11. Timed graded assessments

Assessments are graded papers, separate from the practice engine. A lecturer or university administrator builds one
for a course from that course's question bank:

- **Window and duration.** `opens_at` / `closes_at` define when students may start; `duration_minutes` is the time
  limit for each attempt, capped by the closing time.
- **One attempt per student.** `start_assessment` creates the attempt on first use and resumes the same attempt
  afterwards. Saved answers are returned so a refresh never loses work.
- **Question set is fixed once students begin.** The database rejects new questions and changes to the window,
  duration or pass mark after the first attempt exists, so everyone sits the same paper.
- **Answers save continuously.** `save_assessment_answer` stores each choice and its correctness but never returns
  correctness to the student. Unanswered questions are allowed and count as wrong.
- **Automatic scoring.** `submit_assessment` counts correct saved answers against the paper total. Submission is
  idempotent and the attempt becomes immutable.
- **Review after the window.** `assessment_result` returns the score and the student's choices, but only returns
  `correct_index` and explanations once `closes_at` has passed *and* the lecturer enabled
  **Reveal correct answers after the window closes**. Staff can always review answers.

Students never receive raw `questions`, `assessment_questions`, `assessment_attempts` or `assessment_answers` rows.
The paper arrives only through the security-definer `start_assessment` RPC, which omits `correct_index`. The browser
uses `/student/assessments` for sitting and reviewing, and `/lecturer/assessments` for building papers and watching
participation.

---

## 12. Automated tests and database checks

```bash
npm test
```

You should see **18 specs, 0 failures**. These cover topic-eligibility enforcement, scoring correctness, adaptive
selection, and the timed-assessment rules (window phases, deadlines, countdowns and pass marks).

```bash
npm run build
```

This produces the static production build in `build/` (the SvelteKit adapter is `adapter-static`).

For database evidence, run `supabase/06_verification_queries.sql` in the SQL Editor one block at a time. It
includes:

- Role and membership checks
- Orphan-row checks (rows without a valid `university_id`)
- Cross-tenant course visibility checks
- The lecturer-owned course rule
- Invitation lifecycle checks

During development the full SQL chain and the tenant rules were also validated against a real PostgreSQL engine,
including a second university, RLS enforcement, invitation expiry / usage / revocation, member revival and
tenant suspension.

---

## 13. Deploy to Vercel

1. Push the project to GitHub (`.env` is ignored and stays private).
2. In **https://vercel.com/new**, import the repository.
3. Framework preset: **SvelteKit** (or let Vercel detect it). Build command `npm run build`, output `build`
   (also set in `vercel.json`).
4. Add the environment variables `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`.
5. Deploy.
6. In Supabase → **Authentication → URL Configuration**, set **Site URL** to the Vercel URL and add it to the
   redirect allow-list.

The app is client-rendered (`ssr = false`) with a static fallback, so deep links such as `/platform` and
`/student/challenge` work on refresh.

---

## 14. Presentation script

**Part 0 — Public landing page (2 min)**
1. Open the site signed out. Point out the multi-university positioning, the “Bring your university aboard”
   section and the invitation-only messaging.
2. Use the role tabs and the sample question; show the responsive menu at phone width.

**Part 1 — Platform onboarding (3 min)**
1. Submit a university application at `/register-university`.
2. Sign in as `admin@demo.com` → `/platform`. Approve the application and copy the one-time administrator code.

**Part 2 — University administration (3 min)**
1. Redeem the code in a private window to create the first university administrator.
2. Open `/admin`: show Departments, Courses and the Invitations tab.
3. Create a course-scoped lecturer invitation and a group student invitation. Point out the expiry, usage limit
   and e-mail binding. Show that the code is displayed once.

**Part 3 — Teaching and the adaptive engine (4 min)**
1. Sign in as the lecturer. Open **Courses & Topics** and switch a topic between **Not Taught**, **Current** and
   **Taught**.
2. Open **Question Bank** and show that Not Taught questions are hidden from students.
3. Sign in as the student in a private window. Take the **Daily Challenge**: wrong answer → immediate feedback and
   explanation; right answer → score. Show that only eligible topics appear.
4. Show **Performance** updating and **Recommended practice** prioritising weak topics.

**Part 4 — Isolation and security (3 min)**
1. Show two universities with separate courses and members.
2. Explain that RLS and security-definer functions enforce tenancy, eligibility and append-only history in the
   database.
3. Suspend a university in `/platform` and show that its members immediately lose access.
4. Run `npm test` to show the Jasmine results.

---

## 15. Before the presentation checklist

- [ ] Open the live link early — free Supabase projects pause after inactivity; restore from the dashboard if
      needed.
- [ ] Confirm email confirmation is OFF so demo registrations work instantly.
- [ ] Sign in as each demo account once and confirm the correct workspace loads.
- [ ] Confirm the demo tenant is `active` and the demo memberships exist.
- [ ] Re-run `05_seed_demo_data.sql` if you want a clean attempt history.
- [ ] Test at 320 px, 390 px, 768 px and desktop widths; tables should become cards on small screens.
- [ ] Keep `npm run dev` as a backup in case hosting or internet fails.
- [ ] Keep the `.env` file private and never publish demo passwords on the public landing page.

---

## 16. Troubleshooting

| Problem | Fix |
|---|---|
| `npm` / `node` not recognized | Install Node LTS and reopen the terminal / VS Code. |
| “Supabase is not connected yet” | `.env` missing, misnamed (`.env.txt`), or wrong values. Fix and restart `npm run dev`. |
| Invalid login credentials | Wrong password or the account was never registered. |
| “Database error saving new user” | Run `01`, `02`, `03` and `07` in order. The `handle_new_user` trigger must exist. |
| `function gen_random_bytes(integer) does not exist` | Old `07` used pgcrypto, which Supabase keeps outside the functions' `search_path`. Run `08_fix_invite_functions.sql` once. |
| New account has no workspace | It needs a university membership. Redeem an invitation on `/no-access`, or run `04` for the demo accounts. |
| Invitation code rejected | It may be expired, revoked, exhausted, e-mail-bound to another address, or already used. Create a new one. |
| “Already linked to another university” | v1 allows one active university per account. Remove or suspend the other membership first. |
| Student cannot see a course | The course has no lecturer assigned, belongs to another university, or the student is not enrolled. Assign a lecturer in `/admin`. |
| Platform page is empty | The account needs `profiles.is_platform_admin = true`. Run `04` or set it in the SQL Editor. |
| University suspended | Reactivate it in `/platform`; members will regain access. |
| RLS blocks a legitimate action | Check the membership status (`active`) and the tenant on both the row and the user. Suspended tenants have no access by design. |
| Vercel build fails | Run `npm run build` locally and read the first error. Confirm the output directory is `build`. |
| Deep link 404 on Vercel | The rewrite to `/index.html` in `vercel.json` handles this; confirm the file was deployed. |

---

## 17. Project structure

```text
adaptive-learning-system/
├─ README.md
├─ package.json
├─ svelte.config.js            adapter-static, output build/
├─ vite.config.js
├─ vercel.json                 build/ output + SPA rewrites
├─ .env.example
├─ supabase/
│  ├─ 00_reset_database.sql        wipe everything (SaaS-aware)
│  ├─ 01_schema.sql                base tables
│  ├─ 02_security_rls.sql          base RLS
│  ├─ 03_functions.sql             eligibility, scoring, adaptive engine
│  ├─ 04_promote_demo_users.sql    demo platform admin + memberships
│  ├─ 05_seed_demo_data.sql        demo tenant content and history
│  ├─ 06_verification_queries.sql  evidence queries
│  ├─ 07_saas_migration.sql        multi-tenant schema, RLS, invitations, RPCs
│  ├─ 08_fix_invite_functions.sql  hotfix: no pgcrypto, core uuid + sha256
│  ├─ 09_academic_structure.sql    faculties, programmes, sessions, course lifecycle, feedback
│  ├─ 10_learning_content.sql      lessons and materials
│  └─ 11_assessments.sql           timed graded assessments, attempts and results
├─ static/
│  ├─ favicon.svg              browser tab icon
│  └─ og-image.svg             1200×630 social preview image
├─ spec/logic.spec.js              Jasmine unit tests
└─ src/
   ├─ routes/
   │  ├─ +layout.svelte           app shell, role guards, navigation
   │  ├─ +page.svelte             landing page
   │  ├─ login/                   sign in
   │  ├─ register/                student, lecturer, redirect
   │  ├─ register-university/     public application
   │  ├─ activate-university/     university administrator activation code
   │  ├─ no-access/               redeem invitation / blocked states
   │  ├─ platform/                platform administrator
   │  ├─ admin/                   university administrator
   │  ├─ lecturer/                courses, questions, analytics
   │  └─ student/                 courses, challenge, performance
   └─ lib/
      ├─ supabase.js              browser client (publishable key only)
      ├─ auth.js                  session, profile, membership, university, redemption
      ├─ api.js                   tenant-aware data access and RPC wrappers
      ├─ logic.js                 eligibility, scoring, mastery, adaptive weighting
      ├─ components/              reusable UI
      └─ pages/                   page implementations used by the routes
```

**Commands**

| Command | What it does |
|---|---|
| `npm install` | Install dependencies |
| `npm run dev` | Local dev server at http://localhost:5173 |
| `npm test` | Jasmine specs |
| `npm run build` | Production build in `build/` |

Good luck with your presentation! 🎓

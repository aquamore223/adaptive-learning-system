# AdaptiveLearn

## Multi-University Adaptive Learning and Assessment SaaS Platform

> **Project working title:** AdaptiveLearn\
> **Project type:** Multi-tenant Software as a Service (SaaS)\
> **Primary application:** Web-based adaptive learning and assessment
> platform for universities\
> **Frontend framework:** SvelteKit\
> **Backend and database platform:** Supabase (PostgreSQL,
> Authentication, Row Level Security)\
> **Current development status:** SvelteKit project created and
> development server running; Supabase project created.

------------------------------------------------------------------------

## 1. Project Overview

AdaptiveLearn is intended to be a multi-university SaaS platform that
enables different universities to manage teaching, learning,
assessments, and student progress through one central web application.

Rather than building a separate application for every university, the
platform will serve multiple institutions from a shared application and
database. Each university will have its own isolated academic
environment, users, departments, programmes, courses, learning
materials, assessments, and student records.

The platform's central academic feature is an adaptive learning and
assessment engine. It will monitor students' learning activities and
assessment performance, identify topics that need improvement, and
recommend appropriate learning materials and practice activities.

The system is designed to support multiple universities while ensuring
that one institution cannot access another institution's private
academic data.

### 1.1 Main objectives

-   Allow universities to apply to join the platform.
-   Allow approved universities to manage their own institutional
    environment.
-   Give each university control over lecturer and student access.
-   Use university-issued invitation codes to control lecturer and
    student registration.
-   Allow universities to manage faculties, departments, programmes,
    academic sessions, and courses.
-   Allow lecturers to create and manage learning materials, topics,
    questions, and assessments.
-   Allow students to study enrolled courses, complete lessons, take
    assessments, and monitor their progress.
-   Adapt learning recommendations and assessment difficulty based on
    student performance.
-   Provide university-level and platform-level administration.
-   Enforce secure data isolation between universities.
-   Provide a foundation for future subscription plans and SaaS billing.

------------------------------------------------------------------------

## 2. Multi-Tenant SaaS Concept

The platform will use a **multi-tenant architecture**.

A tenant is an organisation that uses the platform independently. In
this project, each university is a tenant.

For example:

-   University of Ibadan
-   University of Lagos
-   Obafemi Awolowo University
-   Other universities that are approved to join

All universities use the same application, but each university's
academic records and users are associated with that university.

### 2.1 Example of tenant separation

  User         University             Role
  ------------ ---------------------- ----------
  Lecturer A   University of Ibadan   Lecturer
  Student A    University of Ibadan   Student
  Lecturer B   University of Lagos    Lecturer
  Student B    University of Lagos    Student

A lecturer from University of Lagos must not be able to access private
student records belonging to University of Ibadan.

### 2.2 Recommended architecture

Use one Supabase project and one PostgreSQL database initially. Store a
`university_id` on university-owned records and enforce access through
PostgreSQL Row Level Security (RLS) policies.

This approach avoids maintaining a separate database for every
university while still providing tenant-level separation.

The application must never depend only on frontend checks to protect
data. Authorization must also be enforced by the database and trusted
server-side operations.

------------------------------------------------------------------------

## 3. User Roles and Permissions

The platform will have four main user roles.

### 3.1 Platform Super Administrator

This is the platform owner's role. It manages the SaaS platform as a
whole.

Responsibilities:

-   Review university applications.
-   Approve, reject, suspend, or reactivate universities.
-   View platform-wide statistics.
-   Manage university subscriptions and plans when billing is
    introduced.
-   Manage platform-wide settings.
-   Support universities and investigate platform-level issues.

A platform administrator should not automatically receive unrestricted
access to every private academic record. Any exceptional support access
should be controlled, logged, and limited.

### 3.2 University Administrator

Each university has its own administrator or administrative team.

Responsibilities:

-   Manage the university's institutional profile.
-   Configure faculties, departments, programmes, and academic sessions.
-   Manage lecturer and student access.
-   Generate, view, revoke, and monitor invitation codes.
-   Assign lecturers to courses.
-   Manage student enrolments where permitted.
-   Monitor university-level learning and assessment statistics.
-   Manage university settings.

### 3.3 Lecturer

Responsibilities:

-   Access only the university and courses to which they are assigned.
-   Create and manage course topics.
-   Add lessons and learning materials.
-   Create questions and assessments.
-   Set assessment rules and availability.
-   Review student performance.
-   Identify students who need additional support.
-   Review learning progress for their assigned courses.

Lecturers should not be able to access unrelated universities or courses
they have not been assigned to.

### 3.4 Student

Responsibilities:

-   Register using a valid university invitation.
-   Access courses in which they are enrolled.
-   View lessons and learning materials.
-   Complete topics and learning activities.
-   Take eligible assessments.
-   View scores, feedback, and correct answers where the assessment
    rules permit.
-   Receive personalized learning recommendations.
-   Track progress and receive notifications.

Students should only be able to access their own private records and the
learning content made available to them.

------------------------------------------------------------------------

## 4. University Registration and Approval

Universities will have a public registration page, for example:

`/register-university`

A university representative submits an application containing:

-   University name
-   Official university email
-   Contact person's full name
-   Contact person's email
-   Phone number
-   Country
-   University website (optional)

### 4.1 Proposed approval process

1.  The university representative submits an application.
2.  The application is stored with a `pending` status.
3.  The platform super administrator reviews the application.
4.  The administrator approves or rejects it.
5.  If approved, the university becomes an active tenant.
6.  The first university administrator receives an invitation to create
    an account.
7.  The university administrator signs in and configures the
    institution.
8.  The university can begin inviting lecturers and students.

Manual approval is the recommended initial approach. Domain-based
verification or automatic approval can be introduced later if
appropriate.

### 4.2 Suggested university statuses

-   `pending`
-   `active`
-   `rejected`
-   `suspended`

Only an active university should be able to use normal university
services or issue valid new invitations.

------------------------------------------------------------------------

## 5. Lecturer and Student Invitation Codes

A central requirement is that universities---not the general
public---control who can register as a lecturer or student.

The platform will provide an **Invitation and Access Code Management
System**.

### 5.1 Lecturer invitation process

1.  A university administrator opens **User Management → Lecturer
    Invitations**.
2.  The administrator creates an invitation.
3.  The system generates a secure, unique invitation code.
4.  The administrator shares the invitation with the intended lecturer.
5.  The lecturer opens the lecturer registration page.
6.  The lecturer enters the invitation code and registration details.
7.  The server validates the invitation.
8.  If valid, the lecturer account and university membership are
    created.
9.  The invitation is marked as used.
10. The lecturer is directed to the lecturer dashboard.

Example display only:

`UI-LEC-8K4P92`

This is an illustrative code, not a real invitation.

### 5.2 Student invitation process

1.  A university administrator opens **User Management → Student
    Invitations**.
2.  The administrator creates an individual or restricted group
    invitation.
3.  The student receives the invitation code.
4.  The student opens the student registration page.
5.  The student enters the code and required registration details.
6.  The server validates the code and the university's status.
7.  The student account and university membership are created.
8.  The invitation is consumed or its permitted usage count is updated.
9.  The student is directed to the student dashboard.

Student registration details may include:

-   Full name
-   Email address
-   Matriculation number or student identifier
-   Password
-   Department or programme, if required
-   Academic level or year of study, if required
-   Invitation code

The university should define which details are mandatory.

### 5.3 Invitation types

The platform should support:

**Individual invitation** - Intended for one named person or one
registration. - Can be restricted to a specific email address. - Has a
defined expiry date. - Can be revoked before use. - Can only be used
once.

**Restricted group or course invitation** - Can be used by a defined
group of students. - Has a maximum usage count. - Can be restricted to a
university, department, programme, level, or course. - Has an expiry
date. - Must not grant unrestricted access to the whole university.

Individual lecturer invitations are recommended. Group invitations may
be especially useful for large student populations.

### 5.4 Invitation security requirements

Invitation codes are credentials and must be handled securely.

-   Generate codes using cryptographically secure randomness.
-   Store a hash of each code rather than the plain-text code.
-   Display the plain-text code only when it is created, or provide a
    secure invitation link.
-   Validate codes on the server, not only in browser JavaScript.
-   Check the university status, invitation type, expiry, usage limit,
    and any email or academic restrictions.
-   Mark an individual invitation as used atomically so two registration
    requests cannot consume it at the same time.
-   Rate-limit validation attempts to reduce guessing.
-   Allow administrators to revoke unused invitations.
-   Record who created, revoked, or used an invitation and when.
-   Never put Supabase secret keys in browser code.

------------------------------------------------------------------------

## 6. Registration and Access Flow

The proposed user journey is:

``` text
Public Platform Homepage
        |
        +------------------------------+
        |                              |
        v                              v
Register University                Existing User Login
        |
        v
University Application
        |
        v
Platform Administrator Review
        |
        +---- Rejected
        |
        +---- Approved
                 |
                 v
        University Administrator Setup
                 |
                 v
        Configure Academic Structure
                 |
                 v
        Generate Invitations
                 |
          +------+------+
          |             |
          v             v
       Lecturer       Student
      Invitation     Invitation
          |             |
          v             v
      Registration   Registration
          |             |
          v             v
      Lecturer       Student
      Dashboard      Dashboard
```

The application should also support login for existing users and route
each authenticated user to the correct dashboard based on their active
membership and role.

If a user is associated with more than one university, the application
should require an explicit university context selection and verify that
the user is authorized for that context.

------------------------------------------------------------------------

## 7. Proposed Database Design

Supabase will provide the PostgreSQL database and authentication
services.

The schema should be designed around university ownership, user
memberships, academic structure, learning activities, and assessments.

### 7.1 University and account management tables

  -----------------------------------------------------------------------
  Table                               Purpose
  ----------------------------------- -----------------------------------
  `universities`                      Stores registered universities and
                                      their approval status.

  `profiles`                          Stores basic user profile
                                      information linked to Supabase Auth
                                      users.

  `university_memberships`            Connects users to universities and
                                      assigns university-specific roles.

  `invitations`                       Stores hashed lecturer and student
                                      invitation records and their
                                      restrictions.

  `subscriptions`                     Stores university subscription
                                      plan, status, and billing period
                                      when billing is introduced.
  -----------------------------------------------------------------------

The `university_memberships` table is important because it allows one
user to have a role in a particular university without treating a
user-supplied role as trusted.

Suggested membership roles:

-   `university_admin`
-   `lecturer`
-   `student`

The platform super administrator role should be managed separately
through a trusted platform-level authorization mechanism. It must not be
granted merely because a user submits a role value during registration.

### 7.2 Academic management tables

  -----------------------------------------------------------------------
  Table                               Purpose
  ----------------------------------- -----------------------------------
  `faculties`                         Faculties belonging to a
                                      university.

  `departments`                       Departments belonging to a
                                      university and, where applicable, a
                                      faculty.

  `programmes`                        Academic programmes offered by
                                      departments.

  `academic_sessions`                 Academic sessions or years.

  `courses`                           Courses offered by a university or
                                      department.

  `course_enrollments`                Records students enrolled in
                                      courses.

  `course_lecturers`                  Records lecturers assigned to
                                      courses.
  -----------------------------------------------------------------------

Courses with the same course code at different universities must remain
separate records because their content, lecturers, and academic
arrangements may differ.

### 7.3 Learning management tables

  -----------------------------------------------------------------------
  Table                               Purpose
  ----------------------------------- -----------------------------------
  `topics`                            Topics within a course.

  `lessons`                           Learning materials associated with
                                      topics.

  `learning_progress`                 Tracks each student's lesson and
                                      topic progress.

  `learning_recommendations`          Stores recommended lessons or
                                      activities.

  `notifications`                     Stores in-app notifications and
                                      their read status.
  -----------------------------------------------------------------------

### 7.4 Assessment tables

  -----------------------------------------------------------------------
  Table                               Purpose
  ----------------------------------- -----------------------------------
  `questions`                         Question bank owned by a university
                                      and associated with a course/topic.

  `assessments`                       Quizzes, tests, and other
                                      assessment definitions.

  `assessment_questions`              Connects questions to assessments
                                      and defines ordering or marks.

  `student_attempts`                  Records assessment attempts,
                                      scores, and completion details.

  `student_answers`                   Records answers submitted during
                                      attempts.
  -----------------------------------------------------------------------

### 7.5 Important database relationships

A simplified relationship outline:

``` text
universities
    |
    +---- university_memberships ---- profiles
    |
    +---- invitations
    |
    +---- faculties
    |        |
    |        +---- departments
    |                  |
    |                  +---- programmes
    |                  |
    |                  +---- courses
    |
    +---- academic_sessions
    |
    +---- courses
              |
              +---- course_lecturers
              |
              +---- course_enrollments
              |
              +---- topics
                       |
                       +---- lessons
                       |
                       +---- questions
                                  |
                                  +---- assessment_questions
                                               |
                                               +---- assessments
                                                           |
                                                           +---- student_attempts
                                                                      |
                                                                      +---- student_answers
```

This is a conceptual outline. The final schema must define primary keys,
foreign keys, unique constraints, indexes, timestamps, and deletion
rules.

### 7.6 Tenant ownership

Every university-owned record should be associated with a university,
either directly through `university_id` or through a carefully enforced
parent relationship.

For records with both a parent ID and a `university_id`, database
constraints or trusted write operations must ensure that the parent
belongs to the same university. This prevents cross-university
references.

------------------------------------------------------------------------

## 8. Security and Row Level Security (RLS)

Tenant isolation is one of the most important requirements.

Supabase Row Level Security must be enabled on all tables exposed
through the application API that contain private or university-owned
data.

### 8.1 Security principles

-   Users can only access university memberships they are authorized to
    use.
-   Students can access their own private profile, attempts, answers,
    and progress.
-   Lecturers can access and manage only assigned courses and their
    permitted student learning data.
-   University administrators can manage their own university's academic
    environment and memberships.
-   Platform-level administrative actions must use trusted, server-side
    authorization.
-   A user's university ID or role supplied by the browser must never be
    treated as proof of authorization.
-   Sensitive operations such as invitation consumption and role
    assignment should run through trusted server-side code or secure
    database functions.
-   Access to private records must be denied by default.

### 8.2 Example tenant separation

  Record      University ID
  ----------- ---------------
  Student A   `UNI001`
  Student B   `UNI001`
  Student C   `UNI002`
  Student D   `UNI002`

A user belonging to `UNI001` must not be able to read or modify private
records belonging to `UNI002`.

### 8.3 Security testing

Before launch, test at least the following:

-   A student cannot read another student's private records.
-   A student cannot change their own role to lecturer or administrator.
-   A lecturer cannot manage an unassigned course.
-   A university administrator cannot manage another university.
-   A university with a suspended status cannot issue or use normal
    invitations.
-   An expired, revoked, used, or wrong-type invitation is rejected.
-   A forged university ID in a browser request does not bypass RLS.
-   A user cannot create a course or membership for another university
    by changing request data.

------------------------------------------------------------------------

## 9. Adaptive Learning and Assessment Engine

The adaptive learning engine is the core academic feature of the
platform.

Each university manages its own courses, topics, lessons, questions, and
assessments. The engine uses the student's learning history and
performance to recommend what the student should study next.

### 9.1 Proposed learning workflow

1.  A lecturer creates a course.
2.  The lecturer adds topics to the course in the intended teaching
    order.
3.  The lecturer adds lessons and learning materials to each topic.
4.  The lecturer creates questions and associates them with the
    appropriate topics.
5.  The lecturer publishes the topics and learning materials.
6.  An enrolled student opens the course.
7.  The student studies available lessons.
8.  The system records lesson and topic progress.
9.  Eligible assessments are made available.
10. The system marks submitted answers according to the assessment
    rules.
11. The student receives a score and appropriate feedback.
12. The engine identifies weak topics and recommends further study or
    practice.
13. The student's progress is updated.

### 9.2 Preventing questions on topics not yet taught

This is a key functional requirement.

Questions must be linked to topics. Assessments should only include
questions from topics that have been made available to the student
according to the lecturer's publishing and release rules.

A topic should have a clear status, such as:

-   `draft`
-   `published`
-   `archived`

The system should also record release dates or prerequisites where
needed.

A student's topic completion status should be tracked separately from
whether the lecturer has published the topic.

The assessment eligibility logic must check that:

-   The student is enrolled in the course.
-   The topic is published and available.
-   Any release date has passed.
-   Required prerequisite topics have been completed, if prerequisites
    are enabled.
-   The assessment is active and available.
-   The question belongs to an eligible topic.

The system must not rely only on hiding unavailable questions in the
frontend. The server or database must enforce assessment eligibility.

### 9.3 Automatic marking and feedback

For objectively marked questions, the system should:

-   Compare the submitted answer with the correct answer.
-   Calculate marks.
-   Store the attempt and answer records.
-   Display the result when allowed by the assessment settings.
-   Provide the correct answer and an explanation when permitted.

For essay or other manually marked questions, the lecturer may need to
review and award marks.

Assessment settings should control whether students see correct answers
immediately, after submission, after the assessment closes, or only
after lecturer release.

### 9.4 Adaptive recommendations

The system can use indicators such as:

-   Assessment scores.
-   Incorrect answers by topic.
-   Number of attempts.
-   Lesson completion.
-   Time or activity data where collected appropriately.
-   Improvement or decline across attempts.

Example:

If a student repeatedly performs poorly in Topic 2, the system can
recommend:

1.  Review the Topic 2 lesson.
2.  Read the relevant learning material again.
3.  Attempt additional practice questions.
4.  Retry an eligible assessment.

### 9.5 Difficulty adjustment

Questions can be assigned difficulty levels, for example:

-   Easy
-   Medium
-   Hard

The adaptive engine can gradually adjust the difficulty of practice
questions based on demonstrated performance.

The algorithm should be transparent, testable, and evaluated. A simple
rule-based approach is suitable for an initial implementation; more
advanced models can be considered later.

------------------------------------------------------------------------

## 10. Application Pages and Dashboards

The SvelteKit application should separate public pages and role-specific
dashboard areas.

### 10.1 Public pages

Suggested routes:

-   `/` --- Public homepage
-   `/features` --- Platform features
-   `/pricing` --- Plans (when billing is introduced)
-   `/register-university` --- University application
-   `/login` --- Existing user login
-   `/register/lecturer` --- Lecturer registration
-   `/register/student` --- Student registration
-   `/contact` --- Contact page

### 10.2 Platform administrator pages

Suggested route group:

-   `/platform` --- Platform dashboard
-   `/platform/universities` --- University management
-   `/platform/applications` --- Review university applications
-   `/platform/subscriptions` --- Subscription management
-   `/platform/settings` --- Platform settings

### 10.3 University administrator pages

Suggested route group:

-   `/university` --- University dashboard
-   `/university/profile` --- Institutional profile
-   `/university/faculties` --- Faculty management
-   `/university/departments` --- Department management
-   `/university/programmes` --- Programme management
-   `/university/sessions` --- Academic session management
-   `/university/courses` --- Course management
-   `/university/lecturers` --- Lecturer management
-   `/university/students` --- Student management
-   `/university/invitations` --- Invitation management
-   `/university/analytics` --- University analytics

### 10.4 Lecturer pages

Suggested route group:

-   `/lecturer` --- Lecturer dashboard
-   `/lecturer/courses` --- Assigned courses
-   `/lecturer/courses/[courseId]` --- Course workspace
-   `/lecturer/topics` --- Topic management
-   `/lecturer/lessons` --- Learning material management
-   `/lecturer/questions` --- Question bank
-   `/lecturer/assessments` --- Assessment management
-   `/lecturer/students` --- Student performance for assigned courses

### 10.5 Student pages

Suggested route group:

-   `/student` --- Student dashboard
-   `/student/courses` --- Enrolled courses
-   `/student/courses/[courseId]` --- Course learning area
-   `/student/lessons` --- Available lessons
-   `/student/assessments` --- Eligible assessments
-   `/student/progress` --- Learning progress
-   `/student/recommendations` --- Personalized recommendations
-   `/student/notifications` --- Notifications
-   `/student/profile` --- Student profile

These routes are a proposed structure. Access checks must be implemented
in server-side load functions/actions and enforced by database policies.

------------------------------------------------------------------------

## 11. Technology Stack

### 11.1 Frontend

**SvelteKit**

Used to build the web application, public pages, dashboards, server-side
routes, and user interactions.

**JavaScript with JSDoc**

The project was created with JavaScript and JSDoc type checking.
TypeScript can be adopted later if the project requirements change.

**CSS / UI framework**

The application can begin with standard CSS or add Tailwind CSS after
the basic project setup is stable.

### 11.2 Backend and database

**Supabase**

Planned services:

-   Supabase Authentication for user authentication.
-   PostgreSQL for relational data.
-   Row Level Security for database-level authorization.
-   Supabase Storage for learning materials and uploaded files where
    appropriate.
-   Supabase Realtime only where live updates are needed.

**Supabase JavaScript libraries**

The project is intended to use:

-   `@supabase/supabase-js`
-   `@supabase/ssr`

These packages should be installed in the SvelteKit application
directory.

### 11.3 Development and testing tools

-   Node.js and npm
-   Visual Studio Code
-   Git and GitHub
-   Prettier for code formatting
-   ESLint for code quality
-   Vitest for unit testing
-   Playwright for browser-based end-to-end testing when added

------------------------------------------------------------------------

## 12. Current Project Setup

The SvelteKit application was created inside the `my-app` directory.

Expected project location:

``` text
adaptive-learning-system/
└── my-app/
    ├── src/
    ├── static/
    ├── package.json
    ├── package-lock.json
    ├── svelte.config.js
    ├── vite.config.js
    └── ...
```

**Important:** Run SvelteKit and npm commands from the `my-app`
directory, not from the parent `adaptive-learning-system` directory.

In PowerShell:

``` powershell
cd "C:\Users\Olaoluwa\Desktop\final year proj\adaptive-learning-system\my-app"
```

Start the development server:

``` powershell
npm run dev
```

The development server has successfully started at:

``` text
http://localhost:5173/
```

Keep the terminal process running while using the local application.
Press `Ctrl + C` to stop the server.

### 12.1 Supabase setup status

A Supabase project has been created.

The project dashboard's API Keys page provides:

-   A project URL, which must be copied from the project's API/Data API
    settings.
-   A publishable key, which is intended for use in browser-facing
    application code when RLS is correctly configured.
-   A secret key, which is privileged and must only be used in trusted
    server-side environments when required.

**Never commit `.env` files or secret keys to GitHub. Never expose an
`sb_secret_...` key in frontend code.**

Create a `.env` file inside `my-app`:

``` env
PUBLIC_SUPABASE_URL=your_project_url
PUBLIC_SUPABASE_PUBLISHABLE_KEY=your_publishable_key
```

Replace the placeholders with the real values. Do not copy real
credentials into this README.

Install the Supabase packages from inside `my-app`:

``` powershell
npm install @supabase/supabase-js @supabase/ssr
```

The Supabase client and server configuration files still need to be
implemented and tested.

------------------------------------------------------------------------

## 13. Development Roadmap

The project should be implemented in phases. Database design and
authorization should come before building many dashboard pages.

  -----------------------------------------------------------------------
  Phase                   Work                    Expected result
  ----------------------- ----------------------- -----------------------
  1                       SvelteKit and Supabase  Working application
                          configuration           connected to Supabase

  2                       Multi-tenant database   Core schema,
                          architecture            relationships, indexes,
                                                  and RLS

  3                       University registration Universities can apply
                          and approval            and be reviewed

  4                       Platform administrator  Platform owner can
                          dashboard               manage university
                                                  applications

  5                       University              Approved university can
                          administrator setup     configure its
                                                  environment

  6                       Lecturer invitations    Universities can
                          and registration        securely onboard
                                                  lecturers

  7                       Student invitations and Universities can
                          registration            securely onboard
                                                  students

  8                       Academic structure      Faculties, departments,
                          management              programmes, sessions,
                                                  and courses

  9                       Learning content        Lecturers can create
                          management              topics and lessons

  10                      Assessment system       Questions, assessments,
                                                  attempts, marking, and
                                                  feedback

  11                      Adaptive learning       Progress tracking and
                          engine                  personalized
                                                  recommendations

  12                      Analytics and           Student and lecturer
                          notifications           insights and reminders

  13                      Subscription and        SaaS plans and payment
                          billing                 integration

  14                      Testing, security, and  Production-ready
                          deployment              platform
  -----------------------------------------------------------------------

### 13.1 Recommended implementation order

Do not begin by building all dashboards independently. First:

1.  Finalize the database schema.
2.  Define roles and membership rules.
3.  Implement RLS policies and test tenant isolation.
4.  Implement university registration and approval.
5.  Implement invitation generation and secure consumption.
6.  Implement role-specific registration and login.
7.  Build academic management.
8.  Build learning content and assessment features.
9.  Implement and evaluate the adaptive engine.
10. Add analytics, notifications, billing, and deployment.

Subscription payments can be postponed. Universities can initially be
onboarded manually while the core platform is being developed.

------------------------------------------------------------------------

## 14. Important Design Decisions Still to Be Confirmed

The following choices should be confirmed before finalizing the database
schema and registration workflows.

### 14.1 University onboarding

Possible approaches:

-   **Manual approval:** Every university applies and waits for the
    platform administrator's approval. Recommended for the first
    release.
-   **Automatic registration:** Universities receive access immediately
    after registering.
-   **Hybrid approval:** Some universities may qualify for automatic
    approval while others require manual review.

### 14.2 Student invitation codes

Possible approaches:

-   **Individual codes:** Each student receives a separate one-time
    invitation.
-   **Group codes:** A restricted code can be used by a department,
    level, or course group, subject to usage limits and expiry.
-   **Both:** Support individual and group invitations. This is likely
    the most flexible long-term option.

### 14.3 Academic management permissions

Possible approaches:

-   Only university administrators create departments and courses.
-   Lecturers can also create departments and courses.
-   University administrators create departments, while lecturers can
    create courses within departments to which they are assigned.

A sensible starting policy is for university administrators to manage
the institutional structure and for lecturers to manage learning content
within assigned courses. Course creation permissions can be adjusted to
the university's workflow.

### 14.4 Additional decisions

Before production, also define:

-   Whether users may belong to more than one university.
-   Whether universities can have multiple administrators.
-   Whether matriculation numbers must be unique across a university.
-   Whether university email domains are required or optional.
-   Whether student enrollment is automatic or requires administrator
    approval.
-   Whether lecturers can assign other lecturers.
-   Whether assessments are timed and whether attempts are limited.
-   When correct answers and explanations become visible.
-   Whether topic prerequisites are mandatory.
-   What student activity data is collected and how long it is retained.
-   Which subscription plans and usage limits will be offered.

------------------------------------------------------------------------

## 15. Testing and Quality Assurance

Testing should cover the main business rules and security boundaries.

### Authentication and invitations

-   Valid invitations allow the correct account type to register.
-   Lecturer invitations cannot register student accounts, and vice
    versa.
-   Expired, revoked, used, or invalid invitations are rejected.
-   An invitation cannot be consumed more times than its usage limit.
-   Users cannot choose their own privileged role during registration.

### Tenant isolation

-   University A cannot access University B's private records.
-   A lecturer cannot access unassigned courses.
-   A student cannot access another student's private progress or
    answers.
-   A university administrator cannot manage another university.
-   Changing an ID in a browser request does not bypass authorization.

### Learning and assessment

-   Students see only courses in which they are enrolled.
-   Students cannot access unpublished or unreleased topics.
-   Questions are linked to the correct course and topic.
-   Assessments contain only eligible questions.
-   Objective answers are marked correctly.
-   Correct answers are disclosed according to assessment settings.
-   Progress and recommendations update correctly.

### Reliability

-   Form validation handles missing and invalid information.
-   Network and database errors are handled clearly.
-   Sensitive operations are logged appropriately.
-   Database constraints prevent invalid relationships.
-   Backups and recovery procedures are planned before production.

------------------------------------------------------------------------

## 16. Project Scope and Future Enhancements

The first version should focus on the essential multi-university
workflow and adaptive learning features.

Potential future enhancements include:

-   Subscription plans and online payment processing.
-   University-branded portals or custom domains.
-   Bulk student onboarding through approved CSV imports.
-   Email invitations and password recovery.
-   Course completion certificates.
-   Lecturer announcements and messaging.
-   Advanced learning analytics.
-   More sophisticated adaptive recommendation algorithms.
-   Integration with university student information systems.
-   Mobile-friendly progressive web application features.
-   Additional languages and accessibility improvements.

These should be introduced after the core platform is secure and
functional.

------------------------------------------------------------------------

## 17. Definition of a Successful First Release

The first usable release should demonstrate that:

1.  A university can apply and be approved.
2.  An approved university administrator can sign in.
3.  The administrator can configure departments and courses.
4.  The administrator can issue lecturer and student invitations.
5.  Lecturers and students can register using the correct invitations.
6.  Each user receives the correct role and university membership.
7.  Lecturers can publish course topics and lessons.
8.  Students can access their enrolled courses and available lessons.
9.  Students cannot take assessments on unreleased topics.
10. The system can mark eligible questions and provide permitted
    feedback.
11. The system can track student progress and recommend revision.
12. One university cannot access another university's private data.

------------------------------------------------------------------------

## 18. Summary

AdaptiveLearn is planned as a multi-tenant SaaS platform for
universities. Its purpose is to provide a shared but securely separated
environment for university administration, lecturers, and students.

Universities will apply to join the platform and, once approved, manage
their own academic environment. Each university will control lecturer
and student onboarding through secure invitation codes. Lecturers will
manage courses, topics, lessons, and assessments. Students will access
their enrolled courses, complete lessons, take eligible assessments,
receive feedback, and benefit from personalized learning
recommendations.

The platform will be built with SvelteKit and Supabase. PostgreSQL,
university-scoped records, trusted server-side operations, and Row Level
Security will form the foundation for secure multi-university operation.

The most important architectural decision is to implement multi-tenancy
and authorization correctly from the beginning. This will allow the
platform to grow from an initial university-focused academic project
into a service capable of supporting multiple institutions.

------------------------------------------------------------------------

## 19. Development Notes

-   The actual SvelteKit project is in `my-app`.
-   Run commands from `my-app`.
-   The SvelteKit development server has successfully run at
    `http://localhost:5173/`.
-   A Supabase project has been created.
-   Supabase credentials must be stored in local environment variables
    and excluded from version control.
-   The publishable key may be used in browser-facing code only with
    correctly configured RLS.
-   The Supabase secret key must never be exposed in client-side code.
-   Confirm the pending design decisions in Section 14 before
    implementing the final database schema.

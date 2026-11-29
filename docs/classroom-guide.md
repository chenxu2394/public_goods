# Classroom workflow

## Before class

1. Visit `/admin`, which redirects to `/admin/login`, and continue with the
   personal Microsoft account configured in `ADMIN_EMAIL`.
2. Approve each teacher by entering their personal Microsoft account email in
   the control panel.
3. Each approved teacher signs in and creates their own session. Teachers can
   manage only sessions they own.
4. Upload the session whitelist CSV with the columns `student_id,name`.
5. Share the QR code or join URL:
   `https://<web-app-name>.azurewebsites.net/join/<join-token>`.
6. Students open the link and enter the student number and name that exactly
   match the whitelist.
7. Confirm the expected participants have joined, then lock groups. Assignment
   is random, groups contain 3–7 students, and the target size is 5.

## During the experiment

For each round:

1. Choose Baseline, Punishment, or Reward and open the round. The round type is
   locked once the round opens.
2. Students submit contributions from 0 to 10 tokens.
3. For a Baseline round, close and compute the round directly.
4. For a Reward or Punishment round, open the action stage, allow students to
   submit or update actions, and compute when ready.
5. Each action point costs 1 token. A student's total action cost is capped at
   5 tokens and cannot exceed the tokens left from the round endowment after
   contributing. Public returns and received action effects are not spendable
   during that round.
6. Use `/display/<session_id>` for classroom projection and review the results
   before opening the next round.

## After class

Export the session CSV from the admin panel. The export is in long format with
one row per student per round. Treat it as sensitive because it contains student
identifiers and experiment results.

# Plan
1. panel/register.tsx: one `bannerBox` (round border, × top right, lines pre-wrapped) for #open and #switch; bannerRows counts the same lines.
2. Esc closes a shown banner first (takeKey).
3. #switch retires on the board tick when the owner moved off the agent in the panel, or the agent got a new message.
4. Background intro line in the switch banner. No plugin API switches the agent view: keep the steps.
5. Tests in panel/tests/banners.test.tsx; typecheck, claude plugin test ., e2e; merge origin/main; commit.

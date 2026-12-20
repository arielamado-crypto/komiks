# Komiks Shop: pay-per-episode komiks site (GCash)

Developer: Sir Ariel L. Amado

## How it works
1. A reader opens your site, sees the episode cover and free preview pages.
2. They tap **Buy**, see your GCash QR, number, and price, pay, then type in their **GCash Ref No.**
3. You see the request in **admin.html** (with a beep). Check your GCash app. If the payment is there, tap **Approve**.
4. The reader's page **unlocks automatically** and shows their code (e.g. `K7QM-3XRP`). They can use the code on up to 3 devices.

The komiks pages are **encrypted** before upload, so nobody can open them without an approved code, even if they find the file links.

## Files
| File | What it is |
|---|---|
| `index.html` | The public komiks site for readers |
| `admin.html` | Your admin page (login required) |
| `config.js` | Your Supabase link and key (edit this) |
| `common.js`, `style.css` | Shared code and design |
| `setup.sql` | Creates the database (run once) |

## Setup (one time, about 15 minutes)

### 1. Create a free Supabase project
Go to **supabase.com**, then Sign up, then **New project**. Pick a name (e.g. `komiks`), a database password, and region **Southeast Asia (Singapore)**.

### 2. Create the database
In your project, open **SQL Editor**, then New query. Paste **all** of `setup.sql` and click **Run**.

### 3. Create your admin account
- Go to **Authentication**, then **Users**, then **Add user**, then **Create new user**. Enter your email and a password and check **Auto Confirm User**.
- Go back to the **SQL Editor** and run this (use your email):
  ```sql
  insert into public.admins (email) values ('your-email@gmail.com');
  ```
- Recommended: under **Authentication**, then **Sign In / Providers**, turn off **Allow new users to sign up**.

### 4. Put your keys in `config.js`
Go to **Project Settings**, then **API Keys** (or **API**). Copy:
- **Project URL** into `SUPABASE_URL`
- **anon public** or **publishable** key into `SUPABASE_ANON_KEY`

Never use the **service_role / secret** key.

### 5. Put the site online (GitHub Pages)
- Create a new repo, e.g. `komiks`, and upload all the files.
- Go to **Settings**, then **Pages**, then **Deploy from branch: main / root**.
- Your site will be at `https://arielamado-crypto.github.io/komiks/`
- The admin page is at `https://arielamado-crypto.github.io/komiks/admin.html`

To test on your computer first, copy the folder to `C:\wamp64\www\komiks\` and open `http://localhost/komiks/`. It must be **https** or **localhost** for the encryption to work.

### 6. Add your first episode
1. **admin.html → Settings**: site title, GCash name and number, and upload your GCash QR screenshot. Then Save.
2. **Comics**: New Comic (your series title and cover).
3. **Episodes**: New Episode (number, title, price, free preview pages). Then Save.
4. Choose all the page images and click **Encrypt & Upload**. Name your files in order (`page01.jpg`, `page02.jpg`, …).
5. Check **Published** and Save. Then share the site link on Facebook!

## Daily use
- Keep **admin.html** open on your phone or laptop. It beeps when a new request comes in.
- **Approve** only after you see the money in GCash with the same **amount** and **Ref No.**
- **Reject** if there's no payment. The buyer sees your reason.
- **Copy message**: a ready-made Messenger reply with the code.
- **Reset devices**: when a buyer changed phones and hit the device limit.
- **Give a free code**: for promos, contest winners, or reviewers.
- **Sales** tab: totals today, this month, and per episode.

## Good to know
- **Free episodes:** set the price to `0`. Anyone can read them (good for Episode 1 to hook readers).
- **Screenshots** can't be blocked on any website. The device limit and per-episode codes keep sharing small.
- **Revoke** stops a code from working on new devices. Devices that already opened it keep it.
- **Supabase free plan:** 1 GB of storage, which fits roughly 100+ episodes at about 20 pages each. Free projects may be **paused after a period of no activity**. If the site stops loading, log in to Supabase and click **Restore**.
- If sales grow, you can later add **PayMongo** for automatic GCash payments without approving by hand. That needs DTI and BIR registration.

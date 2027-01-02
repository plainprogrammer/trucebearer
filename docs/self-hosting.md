# Keeping your deployment private

How a self-hoster keeps their own deployment files beside this repository without putting them in it. For how the app itself is deployed, read `web/README.md`, "Self-hosting on a home lab", first.

## What `deploy/` is for

Your server's address, the way your secrets are wired up and your deploy scripts are yours, not the project's. They don't belong in a pull request, and they are worth keeping under version control.

This repository ignores a root folder named `deploy/`, whole. Nothing inside it is tracked here. Make it a git repository of your own, keep it private, and your deployment has a history and a backup while your checkout of Trucebearer stays clean.

A clean checkout matters for more than tidiness: `web/bin/release` refuses to run when the checkout has any uncommitted change or untracked file, and `git pull` never meets a conflict in a file you edited for your own server.

## Layout

One layout that works. Only the folder's name is fixed; the rest is yours to arrange.

```
trucebearer/                   your checkout of this repository
├── web/                       the app, with bin/kamal and the example config/deploy.yml
└── deploy/                    your private repository (ignored here)
    ├── README.md
    ├── .gitignore             names .env
    ├── .env                   your values; ignored by your repository too
    ├── .env.example           the names, with no values
    ├── bin/kamal              the wrapper below
    └── web/
        ├── config/deploy.yml  your copy of the example, with your server
        └── .kamal/secrets     names only, read from the environment
```

| File | What it holds | Committed to your repository |
|---|---|---|
| `web/config/deploy.yml` | Your copy of the app's Kamal configuration: your server's address, your SSH user, your accessories | Yes |
| `web/.kamal/secrets` | The name of each secret and where its value comes from. It holds no value | Yes |
| `.env` | The values: your host name, tokens and passwords | No |
| `.env.example` | The same names with no values, so you know what a new machine needs | Yes |

## Setting it up

From the root of your checkout:

```sh
mkdir -p deploy/web/config deploy/web/.kamal deploy/bin
cd deploy
git init
cp ../web/config/deploy.yml web/config/deploy.yml
cp ../web/.kamal/secrets web/.kamal/secrets
printf '.env\n' > .gitignore
```

Then make three edits:

1. **In your `web/config/deploy.yml`,** change the address under `servers.web` to your server's, and anything else that is yours: the SSH user, the tunnel, the time zone.
2. **In your `web/.kamal/secrets`,** change the line that reads the Rails master key. Kamal runs from `deploy/web/`, so the key is two folders up and one across:

   ```sh
   RAILS_MASTER_KEY=$(cat ../../web/config/master.key)
   ```

3. **Write `.env`** with the variables listed under "Self-hosting on a home lab" in `web/README.md`, one `export NAME=value` to a line. The file is read by the shell, so put single quotes around a value with a space or a `<` in it: `export TRUCEBEARER_MAIL_FROM='Trucebearer <play@example.org>'`. Write `.env.example` with the same names and no values, and commit that one.

## Running Kamal from it

Kamal reads its configuration from `config/deploy.yml` and its secrets from `.kamal/secrets` in the folder it is run from. So run it from `deploy/web/`, with the app's own gems, and with your values exported. A small wrapper does all three. Back in the root of your checkout, save it as `deploy/bin/kamal` and make it executable (`chmod +x deploy/bin/kamal`):

```sh
#!/bin/sh
# Runs the app's Kamal with this folder's configuration and values.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
[ -f "$here/.env" ] || { echo "deploy/.env is missing" >&2; exit 1; }
set -a; . "$here/.env"; set +a
export BUNDLE_GEMFILE="$here/../web/Gemfile"
cd "$here/web"
exec bundle exec kamal "$@"
```

It finds its own files, so it works from any folder. From the root of your checkout:

```sh
deploy/bin/kamal config --version=0.2.1                # checks the files render; contacts nothing
deploy/bin/kamal setup --skip-push --version=0.2.1     # the first deploy to a new server
deploy/bin/kamal deploy --skip-push --version=0.2.1    # every later deploy
deploy/bin/kamal logs
```

**The registry login is a token that can only read packages.** Kamal logs in to the registry on your server and stores that login there, so `KAMAL_REGISTRY_PASSWORD` is a token with the `read:packages` scope and nothing more, never one that can write to your repositories.

**Always pass `--skip-push` and `--version=X.Y.Z` to `setup` and `deploy`.** `--skip-push` stops Kamal building an image. Without `--version`, Kamal names the image after the current git commit, and inside `deploy/` that is a commit of your private repository, which is the name of no published image.

The wrapper uses the Kamal that `web/Gemfile.lock` pins, so your deploys and the app's own configuration specs agree on the version. It only works at `deploy/` inside a checkout of this repository.

## Keeping your copy in step

Your `deploy.yml` is a copy, so it does not change when the example does. A release can add a setting, such as a new variable the app reads. After pulling a release, compare the two files from the root of your checkout and bring across what is new:

```sh
diff web/config/deploy.yml deploy/web/config/deploy.yml
```

The only differences should be the ones you made on purpose. `web/CHANGELOG.md` names any new setting in the release that adds it, and `web/.kamal/secrets` changes the same way when a new secret arrives.

## What never to commit, even privately

Secret values: passwords, tokens and the Rails master key. A private repository is still copied to every machine that clones it and to the service that hosts it. Keep the values in `.env`, which your repository ignores, or in a password manager that Kamal reads at deploy time (`kamal secrets` in Kamal's own documentation).

Your server's address and your host name are not secrets, and committing them to your private repository is the point of having it.

## The other sides

- **The home page.** `site/docs/publishing.md` has the steps for publishing it, and `site/README.md`, "Hosting", says what a host needs. A script that does it for your host belongs in `deploy/`.
- **The guide.** The page is `guide/index.html`, and it plays the clips in `guide/video/` by relative path. Publish those two together. The clips are in Git LFS, so the machine that publishes them needs `git lfs install`, and `git lfs pull` if the checkout was cloned before that.

## License

Your copy of `deploy.yml` derives from `web/config/deploy.yml`, which is AGPL-3.0-or-later. That matters only if you publish your copy: publish it under the same license.

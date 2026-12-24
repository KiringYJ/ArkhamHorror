# syntax=docker/dockerfile:1
# The launcher supplies the game image. The interface target can build alone.
ARG GAME=scratch
FROM node:26.7.0-alpine@sha256:aadf416b2cdce311a8811ba3f0608a61b77dbf997500e2eafe781b51f6a0b019 AS interface
ENV LC_ALL=C.UTF-8 VITE_ASSET_HOST="" VITE_SHARED_LOGIN_DOMAIN="" VITE_DEFAULT_LANGUAGE="zh-tw"
WORKDIR /opt/arkham/src/frontend
COPY --from=game-source /frontend/package.json /frontend/tsconfig.json /frontend/vite.config.js /frontend/eslint.config.js /frontend/package-lock.json ./
RUN --mount=type=cache,target=/root/.npm npm ci --ignore-scripts --prefer-offline
WORKDIR /opt/arkham/src
COPY --from=game-source /frontend ./frontend
COPY --from=game-source /contracts ./contracts
COPY --from=game-source /backend/arkham-api/i18n-emitted-keys.json ./backend/arkham-api/
WORKDIR /opt/arkham/src/frontend
COPY local /opt/tw-input
RUN set -eu; set --; \
    if [ -f /opt/tw-input/review.json ]; then set -- "$@" --review /opt/tw-input/review.json; fi; \
    if [ -f /opt/tw-input/arkhamdb/translations/zh/packs.json ]; then set -- "$@" --data /opt/tw-input/arkhamdb; fi; \
    node scripts/zh-tw.mjs "$@" --check-primary --apply --report /tmp/zh-tw.json && node scripts/zh-tw.mjs "$@" --check
RUN env -i HOME=/nonexistent PATH=/usr/local/bin:/usr/bin:/bin /usr/local/bin/node scripts/locale-catalog/generator-launcher.mjs generate.mjs
RUN /usr/local/bin/node /usr/local/lib/node_modules/npm/bin/npm-cli.js run build
RUN env -i HOME=/nonexistent PATH=/usr/local/bin:/usr/bin:/bin /usr/local/bin/node scripts/locale-catalog/generator-launcher.mjs verify-dist.mjs --publish
COPY status.cjs /tmp/status.cjs
RUN node /tmp/status.cjs
COPY try-decks ./dist/try-decks
FROM $GAME
USER yesod
RUN rm -rf /opt/arkham/src/frontend/dist
COPY --from=interface --chown=yesod:yesod /opt/arkham/src/frontend/dist /opt/arkham/src/frontend/dist

# syntax=docker/dockerfile:1

# Pinned by digest (multi-arch index) so a rebuild can't silently pick up a
# different base image than the one that was scanned. Bump deliberately.
ARG NODE_IMAGE=node:24-alpine@sha256:116b800c3754b440ee0aa3ed2f20f5bf3d99a554bfd9adeea09ea8017f6e85f5

# --- deps: the only stage that talks to a package registry ---
FROM ${NODE_IMAGE} AS deps

WORKDIR /app

COPY package.json package-lock.json ./
# Packages come from CodeArtifact, never the public registry: the pipeline
# passes an .npmrc holding a short-lived CodeArtifact token as a BuildKit
# secret. It is mounted for this one RUN only, so the token never lands in a
# layer or the image history. npm rewrites the lockfile's registry.npmjs.org
# URLs to the configured registry.
RUN --mount=type=secret,id=npmrc,target=/root/.npmrc,required=true \
    npm ci --omit=dev --ignore-scripts --no-audit --no-fund

# --- runtime ---
FROM ${NODE_IMAGE}

LABEL app=fincorp-ledger

# Patch OS packages, then remove the package managers: the app never installs
# anything at runtime, and npm's bundled dependencies carry most of the base
# image's CVEs.
RUN apk upgrade --no-cache \
    && rm -rf /usr/local/lib/node_modules \
              /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack \
              /usr/local/bin/yarn /usr/local/bin/yarnpkg /opt/yarn-*

ENV NODE_ENV=production

WORKDIR /app

# Owned by root, so the node user running the app can't modify its own code.
COPY --from=deps /app/node_modules ./node_modules
COPY package.json ./
COPY src/ ./src/

USER node

EXPOSE 3000

HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
    CMD wget --no-verbose --tries=1 --spider http://127.0.0.1:3000/health || exit 1

CMD ["node", "src/server.js"]

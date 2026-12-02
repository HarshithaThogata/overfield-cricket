FROM node:24-bookworm-slim
WORKDIR /app
RUN mkdir -p /var/lib/overfield && chown node:node /var/lib/overfield
COPY server/app.mjs server/account-auth.mjs server/cloud-coach.mjs server/cricket-rules.mjs ./server/
COPY build/web ./build/web
ENV OVERFIELD_HOST=0.0.0.0 OVERFIELD_DATA_DIR=/var/lib/overfield PORT=8090
USER node
EXPOSE 8090
CMD ["node", "server/app.mjs"]


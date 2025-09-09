FROM nginx:alpine
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY . /usr/share/nginx/html
RUN cp /usr/share/nginx/html/login.html /usr/share/nginx/html/index.html || true


FROM nginx:alpine
COPY frontend/default.conf /etc/nginx/conf.d/default.conf
COPY frontend/index.html frontend/style.css frontend/app.js /usr/share/nginx/html/
EXPOSE 8080

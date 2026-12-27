FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
CMD ["sh","-c","[ -d migrations ] || (flask --app app db init && flask --app app db migrate -m init); flask --app app db upgrade && gunicorn -b 0.0.0.0:5000 'app:create_app()'"]

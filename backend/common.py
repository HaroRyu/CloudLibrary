import os
import boto3
import psycopg
from celery import Celery
from psycopg.rows import dict_row


def db():
    return psycopg.connect(os.environ['DATABASE_URL'], row_factory=dict_row)


def storage():
    return boto3.client('s3', endpoint_url=os.environ.get('S3_ENDPOINT'),
                        aws_access_key_id=os.environ['S3_ACCESS_KEY'],
                        aws_secret_access_key=os.environ['S3_SECRET_KEY'], region_name='us-east-1')


BUCKET = os.environ.get('S3_BUCKET', 'library')
queue = Celery('library', broker=os.environ['REDIS_URL'], backend=os.environ['REDIS_URL'])
queue.conf.update(task_serializer='json', result_serializer='json', accept_content=['json'], result_expires=3600)

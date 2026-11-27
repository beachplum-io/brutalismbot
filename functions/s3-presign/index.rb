# frozen_string_literal: true

require 'aws-sdk-s3'

S3 = Aws::S3::Presigner.new

def presign(event:, **_)
  bucket = event['Bucket']
  key    = event['Key']

  S3.presigned_url(:get_object, bucket:, key:)
end

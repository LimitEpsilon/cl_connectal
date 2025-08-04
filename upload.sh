export BUCKET_NAME='f2-joonhyup-testing'
export DCP_FOLDER_NAME='f2-test-dcp'
export REGION='us-east-1'
export DCP_TARBALL_TO_INGEST="${CL_DIR}/build/checkpoints/$1"

# Create an S3 bucket (choose a unique bucket name)
aws s3 mb s3://${BUCKET_NAME} --region ${REGION}
# Create folder for your tarball files
aws s3 mb s3://${BUCKET_NAME}/${DCP_FOLDER_NAME}/
# Upload the file to S3
aws s3 cp ${DCP_TARBALL_TO_INGEST} s3://${BUCKET_NAME}/${DCP_FOLDER_NAME}/

export LOGS_FOLDER_NAME='f2-test-log'

# Create a folder to keep your logs
aws s3 mb s3://${BUCKET_NAME}/${LOGS_FOLDER_NAME}/ --region ${REGION}
# Create a temp file
touch LOGS_FILES_GO_HERE.txt
# Create the folder on S3
aws s3 cp LOGS_FILES_GO_HERE.txt s3://${BUCKET_NAME}/${LOGS_FOLDER_NAME}/
export DCP_TARBALL_NAME=$(basename ${DCP_TARBALL_TO_INGEST})
export CL_DESIGN_NAME=$2

# Call AWS CLI ingestion command
aws ec2 create-fpga-image --name ${CL_DESIGN_NAME} --input-storage-location Bucket=${BUCKET_NAME},Key=${DCP_FOLDER_NAME}/${DCP_TARBALL_NAME} --logs-storage-location Bucket=${BUCKET_NAME},Key=${LOGS_FOLDER_NAME}/ --region ${REGION}

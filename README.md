Script use local snapshots already in place, don´t touch or delete them  
On remote PC:
REMOTE_USER="USER NAME for SSH key"  
REMOTE_HOST="IP"  
create ssh key for user session  
DST_POOL="REMOTE POOL NAME"  

On local pc
SRC_POOL="SOURCE POOL NAME"
SSH_KEY="/home/<private_ssh_key_location>" <- put key from remote PC
REMOTE_ROOT="${DST_POOL}/BACKUP DATASET PATH/NAME"  # all datasets will be created under that root

LOCAL_DATASETS=(
    "${SRC_POOL}/<DATASET1 PATH/NAME>"
    "${SRC_POOL}/<DATASET2 PATH/NAME>"
    "${SRC_POOL}/<DATASET3 PATH/NAME>"
)         

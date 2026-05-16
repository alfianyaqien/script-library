#!/bin/bash

# Before Executing this scripts please read:
# This Script had multiple method to make a syncronization between TSP SHIPHATS
#
# 1) Use Git Remote Method
# 2) Use Directory Method
#
# For Detail please read README.md

SOURCE_DIR="C:/Users/MuhammadAlfianNurulY/Documents/Projects/HSA-SHARE/TSP-PROD/medics";
REMOTE_DIR="C:/Users/MuhammadAlfianNurulY/Documents/Projects/HSA-SHARE/SHIP-SYNC-PROD";

TSP_BRANCH="deploy/prod-rel-20260318";
SHIP_BRANCH="r1/sync-prod";

# Git
TSP_USER_NAME="alfian_yaqien";
TSP_USER_EMAIL="alfian_yaqien@thesoftwarepractice.com";
SHIP_USER_NAME="muhammad_alfian_nurul_yaqien";
SHIP_USER_EMAIL="alfian_yaqien@thesoftwarepractice.com";

# GPG
GPG_PROGRAM=$(which gpg) || "C:\Program Files (x86)\GnuPG\bin"
GPG_INSTALL=false; # Use this to install gpg in Linux environment
SIGN_ID="8C453F130D4D9EDA"; # GPG KeyID
GPG_PASSPHRASE=""; # GPG KeySecret

# Utilities
USE_DIRECTORY=true;
TEST=false; # Use This for Testing Purpose

# Webhook
WEBHOOK_SPACE=""; # Chuong x Amal x alfian_yaqien x Bayu Private Chat
WEBHOOK_API_KEY="";

# Predefined Data
# Can be ignored
COMMIT_MESSAGE="";
SOURCE_REPO="";
TARGET_REPO="";

# Get the Repo Name from TSP GIT
list_app=(
    # "share-medics-insights=origin:git@git.tsp.dev:hsa-share/medics/share-medics-insights.git upstream:git@sgts.gitlab-dedicated.com:wog/hsa/hsa---ship-hats-2.0/hsa-share/medics/share-medics-insights.git"
    "applications=origin:git@git.tsp.dev:hsa-share/medics/applications.git upstream:git@sgts.gitlab-dedicated.com:wog/hsa/hsa---ship-hats-2.0/hsa-share/medics/share-medics-applications.git"
    # "share-medics-smdr=origin:git@git.tsp.dev:hsa-share/medics/share-medics-smdr.git upstream:git@sgts.gitlab-dedicated.com:wog/hsa/hsa---ship-hats-2.0/hsa-share/medics/share-medics-smdr.git"
);

sync () {
    export MSYS_NO_PATHCONV=1;
    export GPG_TTY=$(tty);
    
    echo -e "Sync Code is Starting....";
    echo -e "\n";

    for i in "${list_app[@]}"; do
        app_name=$(echo $i | cut -d'=' -f1);
        remotes=$(echo $i | cut -d'=' -f2);
        origin=$(echo "$remotes" | cut -d' ' -f1 | cut -d':' -f2-);
        upstream=$(echo "$remotes" | cut -d' ' -f2 | cut -d':' -f2-);
        
        cd "${SOURCE_DIR}/$app_name";
        echo "${SOURCE_DIR}/$app_name"
        git fetch;
        git checkout $TSP_BRANCH;
        git reset HEAD~1;
        git restore .;
        git clean -fd;
        if git remote update && git status -uno | grep -q 'Your branch is behind'; then
            if [ $USE_DIRECTORY == true ]; then
                remote_dir "${SOURCE_DIR}/${app_name}" $upstream $app_name;
            else
                remote_add $origin $upstream;
            fi

            job;
        else
            echo "Up-to-date";
        fi
    done

    echo -e "\n";
    echo "Sync-Code updated successfully";
}

# Repository
remote_dir() {
    source=$1;
    remote=$2;
    app_name=$3;
    
    SOURCE_REPO=$(git remote get-url origin);
    git pull;
    
    COMMIT_MESSAGE=$(git log -1 --format="%h - %B");

    rm -rf $REMOTE_DIR/$app_name/src;
    mkdir -p $REMOTE_DIR/$app_name;
    cd $REMOTE_DIR/$app_name;

    TARGET_REPO=$(git remote get-url ship);

    git init;
    git remote add ship $remote;
    git fetch -p ship;
    git checkout --orphan $SHIP_BRANCH;
    git reset --hard ship/$SHIP_BRANCH;

    echo -e "\n";
    if [[ "$OSTYPE" == "linux-gnu"* ]]; then
        echo "This is a Linux system.";
        rsync -av --delete --exclude={'.git','.gitlab-ci.yml','lib','.gitmodules','scripts','Dockerfile','helm','nuget.config','dev_config','solution-filters'} "${source}/" "${REMOTE_DIR}/$app_name";
    elif [[ "$OSTYPE" == "cygwin" ]]; then
        echo "This is a Cygwin (Windows) environment.";
        robocopy "${source}/" "${REMOTE_DIR}/$app_name" /MIR /NFL /NDL /XD ".git" "lib" "scripts" "helm" "dev_config" "solution-filters" /XF ".gitlab-ci.yml" ".gitmodules" "nuget.config" "Dockerfile" || true;
    elif [[ "$OSTYPE" == "msys" ]]; then
        echo "This is a MinGW (Windows) environment.";
        robocopy "${source}/" "${REMOTE_DIR}/$app_name" /MIR /NFL /NDL /XD ".git" "lib" "scripts" "helm" "dev_config" "solution-filters" /XF ".gitlab-ci.yml" ".gitmodules" "nuget.config" "Dockerfile" || true;
    elif [[ "$OSTYPE" == "darwin"* ]]; then
        echo "This is a macOS system.";
    else
        echo "Unknown operating system.";
    fi
    echo "Mirror Done";
    echo -e "\n";
}

# Repository
remote_add() {
    
    # Used by TSP
    origin=$1;

    # Used by SHIPHATS
    upstream=$2;
    
    echo "Remote Repository Start...";
    echo "-----------------------------------------------------------------------------------";
    if git remote get-url tsp > /dev/null 2>&1 && git remote get-url ship > /dev/null 2>&1 ; then
        echo "TSP Repo: $(git remote get-url tsp)";
        echo "SHIP Repo: $(git remote get-url ship)";
    else
        echo "Adding Repository: ${origin}";
        git remote add tsp $origin;

        echo "Adding Repository: ${upstream}";
        git remote add ship $upstream;
    fi
    echo "-----------------------------------------------------------------------------------";
    echo "Remote Repository Done";
}

# Main Job
job () {
    CURRENT_BRANCH=$(git branch --show-current);
    
    #git add .;
    #git stash;

    pre;
    
    if [ $USE_DIRECTORY == false ]; then
        fetch_repository;
    fi

    if [ $TEST == true ] ; then
        test;
    fi

    commit;
    
    git switch $CURRENT_BRANCH;
    post;
    #git stash pop;
}

pre() {
    echo -e "\n";
    install;

    git config user.name "${SHIP_USER_NAME}";
    git config user.email "${SHIP_USER_EMAIL}";
}

post() {
    echo -e "\n";
    
    git config user.name "${TSP_USER_NAME}";
    git config user.email "${TSP_USER_EMAIL}";
}

fetch_repository () {
    echo -e "\n";
    echo "Fetch Repository Start...";
    echo "-----------------------------------------------------------------------------------";
    git fetch -p --all;
    echo "-----------------------------------------------------------------------------------";
    echo "Fetch Repository Done";
}

commit () {
    NOW=$(date +%F);

    mkdir -p ~/logs
    echo "-------------------------" >> ~/logs/CHANGES.log;

    if [ $USE_DIRECTORY == false ]; then
        echo "$(date) - Sync-Code Start" >> ~/logs/CHANGES.log;
        trackRepository;
        checkSyncStatus tsp/${TSP_BRANCH} ship/${SHIP_BRANCH};
    
        git switch --quiet $SHIP_BRANCH;
        git pull --quiet tsp $TSP_BRANCH;

        COMMIT_MESSAGE=$(git log -1 --format="%h - %B");
    fi
    
    echo "$COMMIT_MESSAGE" >> CHANGES.log;
    
    #install;
    #removeKey;
    sign;

    echo "$(date) - Sync-Code End" >> ~/logs/CHANGES.log;
    echo "-------------------------" >> ~/logs/CHANGES.log;

    
    if [ $USE_DIRECTORY == false ]; then
        if git log $SHIP_BRANCH --oneline | grep -q "${COMMIT_MESSAGE}"; then
            echo "$SHIP_BRANCH Up to date";
        else
            git add .;
            git restore --staged logs;
            git commit -S -m "SYNC - $NOW - $COMMIT_MESSAGE";
            git push ship;
        fi
    else
        # gpg;
        git add .;
        git commit -m "SYNC - $NOW - $COMMIT_MESSAGE";
        git push --set-upstream ship $SHIP_BRANCH;
        webhook "${COMMIT_MESSAGE}";
    fi

    #addKey;
}

trackRepository(){
    echo -e "\n";
    echo "Check Branch Availability Start...";
    echo "-----------------------------------------------------------------------------------";
    if git show-ref --verify "refs/heads/${TSP_BRANCH}" > /dev/null 2>&1 && git show-ref --verify "refs/heads/${SHIP_BRANCH}" > /dev/null 2>&1; then
        echo "The branch exists locally.";
    else
        echo "track: tsp/${TSP_BRANCH}";
        git checkout --track -q tsp/${TSP_BRANCH};

        echo "track: ship/${SHIP_BRANCH}";
        git checkout --track -q ship/${SHIP_BRANCH};
    fi
    echo "-----------------------------------------------------------------------------------";
    echo "Check Branch Availability Done";
}

checkSyncStatus () {
    origin=$1
    upstream=$2
    
    echo -e "\n";
    echo "Check Sync Status Start...";
    echo "-----------------------------------------------------------------------------------";
    if git diff --quiet --no-merges "${upstream}...${origin}"; then
        echo -e "No differences between origin and upstream, nothing to update";
        echo "-----------------------------------------------------------------------------------";
        echo "Check Sync Status Done";
        
        echo -e "\n";
        echo -e "Sync Code is Done";
        exit;
    fi
    echo "-----------------------------------------------------------------------------------";
}

sign () {
    if ! gpgconf --list-dir agent-socket > /dev/null 2>&1; then
        eval $(gpg-agent --daemon);
    fi
    
    git config commit.gpgSign true;
}

# GPG
install () {

    if [ $GPG_INSTALL == true ]; then
        apt update && apt-get install -y gnupg;
    fi

    git config user.signingkey $SIGN_ID;
}

# Utilities
gpg () {
    gpg_dir="~/tmp";

    # git config gpg.program "$GPG_PROGRAM";

    mkdir -p $gpg_dir;

    echo "Export Encrypted Key";
    gpg --batch --yes --pinentry-mode loopback --passphrase $GPG_PASSPHRASE --output "$gpg_dir/$SIGN_ID.enc.asc" --armor --export-secret-key $SIGN_ID;
    
    echo "Remove Password";
    echo "$GPG_PASSPHRASE" | gpg --batch --yes --command-fd 0 --passphrase-fd 0 --pinentry-mode loopback --edit-key $SIGN_ID <<EOF
    passwd
    ''
    ''
    save
    quit
EOF

    #echo "Start Exporting";
    #gpg --batch --yes --pinentry-mode loopback --passphrase $GPG_PASSPHRASE --output "$gpg_dir/$SIGN_ID.asc" --armor --export-secret-keys $SIGN_ID;
    
    
    #echo "Delete Key";
    #gpg --batch --yes --delete-secret-keys $SIGN_ID;
    
    #echo "Import Key";
    #gpg --batch --yes --import "$gpg_dir/$SIGN_ID.asc";
}

test () {
    git checkout --track tsp/$TSP_BRANCH;
    git switch $TSP_BRANCH;
    NOW=$(date "+%Y-%m-%d %H:%M:%S");
    echo "TEST $NOW" > TEST.TXT;
    git add TEST.TXT;
    git commit -m "Test $NOW";
    git push tsp;
}

webhook () {
    message=$1;
    
    CHAT_WEBHOOK="https://chat.googleapis.com/v1/spaces/AAAAiyRio3s/messages?key=AIzaSyDdI0hCZtE6vySjMm-WEfRq3CPzqKqqsHI&token=6BDf7IdoLJnFDS_Ncld3tus-7Lj00Kt_HaMHMyx1BlA";
    
    SYNC_NOTIFY_MESSAGE="{\"text\": \" *[PROD]* \n New commit from TSP Gitlab was pushed to SHIP HATS Gitlab. \n\n *message*: \`${message}\` \n\n *source_repository*: \`${SOURCE_REPO}\` \n *target_repository*: \`${TARGET_REPO}\`\n *source_branch*: \`${TSP_BRANCH}\` \n *target_branch*: \`${SHIP_BRANCH}\` \n \n *status*: Synced  \"}"; 
    #WEBHOOK_MESSAGE="{\"text\": \"_The pipeline will be triggered when_ \`${SHIP_BRANCH}\` _branch merges to_ \`uat/0.0.3\` _branch_\"}";

    echo -e $SYNC_NOTIFY_MESSAGE;

    curl -H 'Content-Type: application/json' -H 'charset=UTF-8' -X POST "${CHAT_WEBHOOK}" --data "${SYNC_NOTIFY_MESSAGE}";
    #curl -H 'Content-Type: application/json' -H 'charset=UTF-8' -X POST "${GG_CHAT_WEBHOOK}" --data "${WEBHOOK_MESSAGE}";
}

# google_webhook () {
#     GOOGLE_CHAT_WEBHOOK="https://chat.googleapis.com/v1/spaces/AAAAiyRio3s/messages?key=AIzaSyDdI0hCZtE6vySjMm-WEfRq3CPzqKqqsHI&token=6BDf7IdoLJnFDS_Ncld3tus-7Lj00Kt_HaMHMyx1BlA";
#     #curl -s -H 'Content-Type: application/json' -H 'charset=UTF-8' -X POST "${GOOGLE_CHAT_WEBHOOK}" --data "${SYNC_NOTIFY_MESSAGE}";
# }

sync;

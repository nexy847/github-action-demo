#!/bin/sh
set -eu

if [ -f /kube-host/config ]; then
    mkdir -p /var/jenkins_home/.kube

    awk '
        /^[[:space:]]*server: https:\/\/127\.0\.0\.1:/ {
            sub(/https:\/\/127\.0\.0\.1:/, "https://host.docker.internal:")
            print
            next
        }
        /^[[:space:]]*certificate-authority-data:/ {
            print "    insecure-skip-tls-verify: true"
            next
        }
        { print }
    ' /kube-host/config > /var/jenkins_home/.kube/config

    chmod 600 /var/jenkins_home/.kube/config
fi

exec /usr/local/bin/jenkins.sh

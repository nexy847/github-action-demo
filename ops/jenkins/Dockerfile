FROM jenkins/jenkins:lts-jdk17

USER root

RUN apt-get update \
    && apt-get install -y curl maven docker.io \
    && curl -fsSL https://dl.k8s.io/release/v1.31.4/bin/linux/amd64/kubectl -o /usr/local/bin/kubectl \
    && chmod +x /usr/local/bin/kubectl \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

COPY plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli -f /usr/share/jenkins/ref/plugins.txt

COPY init.groovy.d /usr/share/jenkins/ref/init.groovy.d
COPY jenkins-wrapper.sh /usr/local/bin/jenkins-wrapper.sh
RUN chmod +x /usr/local/bin/jenkins-wrapper.sh

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/jenkins-wrapper.sh"]

USER jenkins

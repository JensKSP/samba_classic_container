FROM servercontainers/samba AS samba_classic

COPY ./nmbd /container/config/runit/nmbd

# Alpine links /var/run to /run. The upstream entrypoint creates both paths.
RUN chmod +x /container/config/runit/nmbd/run \
    && sed -i 's|^mkdir /run/samba /var/run/samba$|mkdir -p /run/samba /var/run/samba|' /container/scripts/entrypoint.sh

EXPOSE 137/udp
EXPOSE 138/udp

CMD [ "runsvdir","-P", "/container/config/runit" ]

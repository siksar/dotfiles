{ pkgs, ... }:

let
  version = "1.8.1";
  image = n: "ghcr.io/n8n-io/n8n-sandbox-service-${n}:${version}";
  dir = "/var/lib/n8n-sandbox";
  net = "n8n-sandbox";
  iface = "podman-sbx";
  tls = "n8n-sandbox-tls";
in
{
  virtualisation.oci-containers.backend = "podman";

  networking.firewall.interfaces.${iface} = {
    allowedUDPPorts = [ 53 ];
    allowedTCPPorts = [ 53 ];
  };

  systemd.services.n8n-sandbox-init = {
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    path = [ pkgs.podman pkgs.openssl ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      StateDirectory = "n8n-sandbox";
      StateDirectoryMode = "0700";
    };
    script = ''
      umask 077
      if [ ! -s ${dir}/env ]; then
        a=$(openssl rand -hex 24)
        r=$(openssl rand -hex 24)
        t=$(openssl rand -hex 24)
        printf '%s\n' \
          "SANDBOX_API_KEYS=$a" \
          "SANDBOX_API_RUNNER_REGISTRATION_TOKEN=$t" \
          "SANDBOX_RUNNER_REGISTRATION_TOKEN=$t" \
          "SANDBOX_API_RUNNER_API_KEY=$r" \
          "SANDBOX_RUNNER_API_KEYS=$r" > ${dir}/env
        printf 'N8N_SANDBOX_SERVICE_API_KEY=%s\n' "$a" > ${dir}/n8n.env
      fi
      if podman network exists ${net} && [ "$(podman network inspect ${net} --format '{{.NetworkInterface}}')" != ${iface} ]; then
        podman rm -f sandbox-runner-1 sandbox-api || true
        podman network rm ${net}
      fi
      podman network exists ${net} || podman network create --interface-name ${iface} ${net}
      podman volume exists ${tls} || podman volume create ${tls}
      if [ ! -e ${dir}/tls-${version} ]; then
        podman run --rm --user 0:0 --entrypoint sh -e NUM_RUNNERS=1 -v ${tls}:/tls ${image "api"} -c \
          'bootstrap-mtls.sh --out-dir /tls --api-san sandbox-api --control-san-prefix sandbox-runner --world-readable && chown -R sandbox-api:sandbox-api /tls/api && chmod -R a+rX /tls'
        touch ${dir}/tls-${version}
      fi
    '';
  };

  virtualisation.oci-containers.containers = {
    sandbox-api = {
      image = image "api";
      environmentFiles = [ "${dir}/env" ];
      environment = {
        SANDBOX_API_GRPC_TLS_CERT_FILE = "/tls/api/grpc-server.crt";
        SANDBOX_API_GRPC_TLS_KEY_FILE = "/tls/api/grpc-server.key";
        SANDBOX_API_GRPC_TLS_CLIENT_CA_FILE = "/tls/api/ca.crt";
        SANDBOX_API_RUNNER_CONTROL_GRPC_TLS_CA_FILE = "/tls/api/ca.crt";
        SANDBOX_API_RUNNER_CONTROL_GRPC_TLS_CERT_FILE = "/tls/api/control-grpc-api-client.crt";
        SANDBOX_API_RUNNER_CONTROL_GRPC_TLS_KEY_FILE = "/tls/api/control-grpc-api-client.key";
        SANDBOX_API_RUNNER_CONTROL_GRPC_TLS_SERVER_NAME = "sandbox-runner-1";
      };
      volumes = [ "${tls}:/tls:ro" ];
      ports = [ "127.0.0.1:3200:8080" ];
      networks = [ net ];
    };

    sandbox-runner-1 = {
      image = image "runner-dind";
      privileged = true;
      environmentFiles = [ "${dir}/env" ];
      environment = {
        SANDBOX_RUNNER_API_GRPC_ADDR = "sandbox-api:9090";
        SANDBOX_RUNNER_HTTP_BASE_URL = "https://sandbox-runner-1:8080";
        SANDBOX_RUNNER_CONTROL_GRPC_LISTEN_ADDR = ":9091";
        SANDBOX_RUNNER_CONTROL_GRPC_ADVERTISE_ADDR = "sandbox-runner-1:9091";
        SANDBOX_RUNNER_ID = "runner-1";
        SANDBOX_RUNNER_DOCKER_SANDBOX_IMAGE = image "sandbox";
        SANDBOX_RUNNER_REGISTRATION_GRPC_CA_FILE = "/tls/runner/ca.crt";
        SANDBOX_RUNNER_REGISTRATION_GRPC_CERT_FILE = "/tls/runner/grpc-client.crt";
        SANDBOX_RUNNER_REGISTRATION_GRPC_KEY_FILE = "/tls/runner/grpc-client.key";
        SANDBOX_RUNNER_REGISTRATION_GRPC_SERVER_NAME = "sandbox-api";
        SANDBOX_RUNNER_CONTROL_GRPC_TLS_CERT_FILE = "/tls/runner/control-grpc-server.crt";
        SANDBOX_RUNNER_CONTROL_GRPC_TLS_KEY_FILE = "/tls/runner/control-grpc-server.key";
        SANDBOX_RUNNER_CONTROL_GRPC_TLS_CLIENT_CA_FILE = "/tls/runner/ca.crt";
      };
      volumes = [ "${tls}:/tls:ro" ];
      networks = [ net ];
    };
  };

  systemd.services.podman-sandbox-api = {
    requires = [ "n8n-sandbox-init.service" ];
    after = [ "n8n-sandbox-init.service" ];
  };
  systemd.services.podman-sandbox-runner-1 = {
    requires = [ "n8n-sandbox-init.service" ];
    after = [ "n8n-sandbox-init.service" "podman-sandbox-api.service" ];
    wants = [ "podman-sandbox-api.service" ];
  };

  services.n8n.environment = {
    N8N_INSTANCE_AI_SANDBOX_ENABLED = "true";
    N8N_INSTANCE_AI_SANDBOX_PROVIDER = "n8n-sandbox";
    N8N_INSTANCE_AI_SANDBOX_API_URL = "http://127.0.0.1:3200";
    N8N_SANDBOX_SERVICE_URL = "http://127.0.0.1:3200";
  };

  systemd.services.n8n = {
    wants = [ "podman-sandbox-api.service" ];
    after = [ "podman-sandbox-api.service" ];
    serviceConfig.EnvironmentFile = [ "-${dir}/n8n.env" ];
  };
}

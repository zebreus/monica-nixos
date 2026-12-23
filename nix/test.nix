# Monica behind nginx. Someone signs up, the queue worker sends them the email
# to verify their address, and the setup runs a second time.
module: {
  name = "monica";

  nodes.server =
    { pkgs, ... }:
    {
      imports = [ module ];
      virtualisation.memorySize = 2048;

      services.monica = {
        enable = true;
        hostName = "localhost";
        settings = {
          APP_URL = "http://localhost";
          APP_KEY_FILE = pkgs.writeText "key" "base64:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
        };
      };
    };

  testScript = ''
    import re
    import shlex


    def curl(*arguments):
        cookies = ["--cookie", "/tmp/cookies", "--cookie-jar", "/tmp/cookies"]
        command = ["curl", "--silent", "--show-error", "--fail-with-body", *cookies, *arguments]
        return server.succeed(shlex.join(command))


    server.wait_for_unit("monica-queue.service")
    server.wait_for_unit("monica-scheduler.service")
    server.wait_for_unit("nginx.service")
    server.wait_for_open_port(80)

    with subtest("someone signs up, and the queue sends them an email"):
        page = curl("http://localhost/register")
        [token] = set(re.findall(r'name="_token" value="([^"]+)"', page))
        fields = {
            "_token": token,
            "first_name": "Ada",
            "last_name": "Lovelace",
            "email": "ada@example.org",
            "password": "Analytical-Engine-1843",
            "password_confirmation": "Analytical-Engine-1843",
            "terms": "on",
        }
        form = [argument for name, value in fields.items() for argument in ["--data-urlencode", f"{name}={value}"]]
        redirect = curl(*form, "--output", "/dev/null", "--write-out", "%{redirect_url}", "http://localhost/register")
        # Monica's links are HTTPS in production.
        assert redirect == "https://localhost/verify-email", redirect
        server.wait_until_succeeds("journalctl -u monica-queue.service | grep 'VerifyEmail .* DONE'")

    with subtest("artisan reaches the database"):
        server.succeed("monica monica:make-administrator --email=ada@example.org")

    with subtest("the setup runs again, and Monica with it"):
        server.systemctl("restart monica-setup.service")
        server.wait_for_unit("phpfpm-monica.service")
        curl("http://localhost/up")
  '';
}

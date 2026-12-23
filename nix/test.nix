# Monica behind nginx. Someone signs up, the queue worker sends them the email
# to verify their address, and the setup runs a second time.
package: {
  name = "monica_6";

  nodes.server =
    { pkgs, ... }:
    {
      imports = [ ./module.nix ];
      virtualisation.memorySize = 2048;

      services.monica_6 = {
        enable = true;
        inherit package;
        hostName = "localhost";
        flags.carddav = true;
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


    server.wait_for_unit("monica_6-queue.service")
    server.wait_for_unit("monica_6-scheduler.service")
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
        server.wait_until_succeeds("journalctl -u monica_6-queue.service | grep 'VerifyEmail .* DONE'")

    with subtest("artisan reaches the database"):
        server.succeed("monica_6 monica:make-administrator --email=ada@example.org")
        server.succeed("monica_6 monica:list-flags | grep 'carddav: on for every account'")

    with subtest("the setup runs again, and Monica with it"):
        server.systemctl("restart monica_6-setup.service")
        server.wait_for_unit("phpfpm-monica_6.service")
        curl("http://localhost/up")
  '';
}

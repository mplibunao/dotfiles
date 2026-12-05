_:

{
  programs.ssh = {
    enable = true;

    # Opt out of deprecated default values
    enableDefaultConfig = false;

    # Home Manager writes the "*" block last, after the specific hosts.
    settings = {
      "*" = {
        IdentityFile = "~/.ssh/id_ed25519";
        AddKeysToAgent = "yes";
        UseKeychain = "yes";
      };

      "github.com" = {
        HostName = "github.com";
        User = "git";
        IdentityFile = "~/.ssh/id_ed25519";
      };

      # Bitbucket (work). Bitbucket Cloud serves SSH on ssh.bitbucket.org; this
      # alias sends existing git@bitbucket.org: remotes there unchanged.
      "bitbucket.org" = {
        HostName = "ssh.bitbucket.org";
        User = "git";
        IdentityFile = "~/.ssh/bitbucket_wizy";
      };
    };
  };
}

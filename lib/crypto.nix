{
  ssh = {
    kexAlgorithms = [
      "mlkem768x25519-sha256"
      "sntrup761x25519-sha512"
      "sntrup761x25519-sha512@openssh.com"
    ];
    ciphers = [
      "aes256-gcm@openssh.com"
      "chacha20-poly1305@openssh.com"
    ];
    macs = [ "hmac-sha2-512-etm@openssh.com" ];
    # Clients too old for the hybrid signature fall back to Ed25519.
    hostKeyTypes = [
      "mldsa44-ed25519"
      "ed25519"
    ];
  };
  tls = {
    opensslGroups = [ "X25519MLKEM768" ];
    caddyProtocols = "tls1.3";
  };
  age.recipientPrefixes = [
    "age1pq1"
    "age1tagpq1"
  ];
  # Applies when a disk is formatted; existing volumes keep what they were created with.
  disk.luksFormatArgs = [
    "--cipher=aes-xts-plain64"
    "--key-size=512"
    "--hash=sha512"
    "--pbkdf=argon2id"
  ];
}

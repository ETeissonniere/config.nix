# Each program spells the same algorithms its own way, so values are grouped by reader.
{
  ssh.kexAlgorithms = [
    "mlkem768x25519-sha256"
    "sntrup761x25519-sha512"
    "sntrup761x25519-sha512@openssh.com"
  ];
  tls.opensslGroups = [ "X25519MLKEM768" ];
  age.recipientPrefixes = [
    "age1pq1"
    "age1tagpq1"
  ];
}

{
  containers.coredns = {
    # LAN clients use its static address as their resolver.
    network.role = "lan";
    limits = {
      MemoryMax = "256M";
      TasksMax = 128;
    };
  };
}

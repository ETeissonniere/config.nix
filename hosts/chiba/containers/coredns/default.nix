{
  containers.coredns = {
    network.role = "lan";
    limits = {
      MemoryMax = "256M";
      TasksMax = 128;
    };
  };
}

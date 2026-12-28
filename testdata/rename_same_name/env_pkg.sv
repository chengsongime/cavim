package env_pkg;
  class agent;
    int count;
  endclass
  class env;
    typedef agent agent_t;
    agent_t agent;
    function void build();
      agent = new;
      agent.count = 1;
    endfunction
  endclass
endpackage

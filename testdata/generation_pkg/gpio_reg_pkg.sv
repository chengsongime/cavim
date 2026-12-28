// A second package that also declares NumAlerts (as every OpenTitan
// *_reg_pkg does): the child's own import decides which one it means.
package gpio_reg_pkg;
  parameter int NumAlerts = 4;
endpackage

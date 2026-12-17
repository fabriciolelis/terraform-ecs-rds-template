# Module calls renamed in v2.0.0. These blocks move existing state to the new
# addresses, so the rename alone plans no replacements on an upgraded stack.

moved {
  from = module.mySQL-rds
  to   = module.rds
}

moved {
  from = module.s3-admin-front
  to   = module.frontend
}

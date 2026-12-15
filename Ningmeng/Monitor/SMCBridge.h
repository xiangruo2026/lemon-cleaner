#pragma once

#include <stdbool.h>

// User-space AppleSMC transport. There is no privileged helper.
// Temperature keys themselves live in SampleEngine.swift.

bool nm_smc_open(void);
void nm_smc_close(void);

// `key` is a 4-character SMC key. On success, `out_value` is the decoded number.
bool nm_smc_read(const char *key, double *out_value);

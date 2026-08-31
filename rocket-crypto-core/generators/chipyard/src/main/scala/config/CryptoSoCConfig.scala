package chipyard

import org.chipsalliance.cde.config.Config

class CryptoSoCConfig extends Config(
  new freechips.rocketchip.subsystem.WithDefaultMMIOPort ++
  new freechips.rocketchip.rocket.WithNHugeCores(1) ++
  new chipyard.config.AbstractConfig)

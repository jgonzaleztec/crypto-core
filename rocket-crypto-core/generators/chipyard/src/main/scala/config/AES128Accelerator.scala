package chipyard

import chisel3._
import chisel3.util._
import freechips.rocketchip.prci._
import freechips.rocketchip.subsystem.{BaseSubsystem, PBUS}
import org.chipsalliance.cde.config.{Parameters, Field, Config}
import freechips.rocketchip.diplomacy._
import freechips.rocketchip.regmapper.{RegField, RegWriteFn, RegReadFn}
import freechips.rocketchip.tilelink._
import freechips.rocketchip.amba.axi4._
import freechips.rocketchip.resources.{SimpleDevice, Resource, ResourceBindings, ResourceAddress}

// ── Parámetros ────────────────────────────────────────────────
case class AES128Params(
  address:    BigInt = 0x10040000,
  useAXI4:    Boolean = true,
  useBlackBox: Boolean = true
)
case object AES128Key extends Field[Option[AES128Params]](None)

// ── BlackBox del módulo de Emilio ─────────────────────────────
class AES128RegisterInterface extends BlackBox with HasBlackBoxPath {
  val io = IO(new Bundle {
    val clk   = Input(Clock())
    val rst_n = Input(Bool())
    val addr  = Input(UInt(6.W))
    val wdata = Input(UInt(32.W))
    val rdata = Output(UInt(32.W))
    val we    = Input(Bool())
    val re    = Input(Bool())
    val ack   = Output(Bool())
  })
  addPath("/home/cers/Escritorio/chipyard/generators/chipyard/src/main/resources/vsrc/AES128RegisterInterface.sv")
  addPath("/home/cers/Escritorio/chipyard/generators/chipyard/src/main/resources/vsrc/AES128Core.sv")
  addPath("/home/cers/Escritorio/chipyard/generators/chipyard/src/main/resources/vsrc/AES128KeySchedule.sv")
  addPath("/home/cers/Escritorio/chipyard/generators/chipyard/src/main/resources/vsrc/AESDatapath.sv")
  addPath("/home/cers/Escritorio/chipyard/generators/chipyard/src/main/resources/vsrc/SubBytes.sv")
  addPath("/home/cers/Escritorio/chipyard/generators/chipyard/src/main/resources/vsrc/ShiftRows.sv")
  addPath("/home/cers/Escritorio/chipyard/generators/chipyard/src/main/resources/vsrc/MixColumns.sv")
  addPath("/home/cers/Escritorio/chipyard/generators/chipyard/src/main/resources/vsrc/AddRoundKey.sv")
}

// ── Lógica del acelerador (compartida entre TL y AXI4) ────────
trait AES128Module {
  implicit val p: Parameters
  val clock: Clock
  val reset: Reset

  def buildAES(regmap: (Int, Seq[freechips.rocketchip.regmapper.RegField])*): Unit = ()

  def connectAES(node: Any): Unit = {
    val aes = Module(new AES128RegisterInterface)
    aes.io.clk   := clock
    aes.io.rst_n := !reset.asBool

    val key0   = RegInit(0.U(32.W))
    val key1   = RegInit(0.U(32.W))
    val key2   = RegInit(0.U(32.W))
    val key3   = RegInit(0.U(32.W))
    val data0  = RegInit(0.U(32.W))
    val data1  = RegInit(0.U(32.W))
    val data2  = RegInit(0.U(32.W))
    val data3  = RegInit(0.U(32.W))
    val ctrl   = RegInit(0.U(32.W))
    val busy       = RegInit(false.B)
    val data_ready = RegInit(false.B)
    val out0   = RegInit(0.U(32.W))
    val out1   = RegInit(0.U(32.W))
    val out2   = RegInit(0.U(32.W))
    val out3   = RegInit(0.U(32.W))

    val s_idle :: s_write_key :: s_write_data :: s_start :: s_wait :: s_read :: Nil = Enum(6)
    val state = RegInit(s_idle)
    val step  = RegInit(0.U(4.W))

    val addr_r  = RegInit(0.U(6.W))
    val wdata_r = RegInit(0.U(32.W))
    val we_r    = RegInit(false.B)
    val re_r    = RegInit(false.B)

    aes.io.addr  := addr_r
    aes.io.wdata := wdata_r
    aes.io.we    := we_r
    aes.io.re    := re_r

    we_r := false.B
    re_r := false.B

    val ctrl_prev = RegNext(ctrl)
    val start = ctrl(0) && !ctrl_prev(0)

    switch(state) {
      is(s_idle) {
        when(start) { state := s_write_key; step := 0.U; busy := true.B; data_ready := false.B }
      }
      is(s_write_key) {
        we_r := true.B
        switch(step) {
          is(0.U) { addr_r := 0x00.U; wdata_r := key0; step := 1.U }
          is(1.U) { addr_r := 0x04.U; wdata_r := key1; step := 2.U }
          is(2.U) { addr_r := 0x08.U; wdata_r := key2; step := 3.U }
          is(3.U) { addr_r := 0x0C.U; wdata_r := key3; step := 0.U; state := s_write_data }
        }
      }
      is(s_write_data) {
        we_r := true.B
        switch(step) {
          is(0.U) { addr_r := 0x10.U; wdata_r := data0; step := 1.U }
          is(1.U) { addr_r := 0x14.U; wdata_r := data1; step := 2.U }
          is(2.U) { addr_r := 0x18.U; wdata_r := data2; step := 3.U }
          is(3.U) { addr_r := 0x1C.U; wdata_r := data3; step := 0.U; state := s_start }
        }
      }
      is(s_start) {
        we_r := true.B; addr_r := 0x20.U; wdata_r := 1.U; state := s_wait
      }
      is(s_wait) {
        re_r := true.B; addr_r := 0x24.U
        when(aes.io.rdata(1)) { state := s_read; step := 0.U }
      }
      is(s_read) {
        re_r := true.B
        switch(step) {
          is(0.U) { addr_r := 0x28.U; step := 1.U }
          is(1.U) { out0 := aes.io.rdata; addr_r := 0x2C.U; step := 2.U }
          is(2.U) { out1 := aes.io.rdata; addr_r := 0x30.U; step := 3.U }
          is(3.U) { out2 := aes.io.rdata; addr_r := 0x34.U; step := 4.U }
          is(4.U) { out3 := aes.io.rdata; state := s_idle; busy := false.B; data_ready := true.B }
        }
      }
    }

    val stat = Cat(0.U(30.W), data_ready, busy)
    (key0, key1, key2, key3, data0, data1, data2, data3, ctrl, stat, out0, out1, out2, out3)
  }
}

// ── Wrapper TileLink ──────────────────────────────────────────
class AES128TL(params: AES128Params, beatBytes: Int)(implicit p: Parameters)
  extends ClockSinkDomain(ClockSinkParameters())(p) {

  val device = new SimpleDevice("aes128", Seq("ucbbar,aes128"))
  val node = TLRegisterNode(
    Seq(AddressSet(params.address, 0x3F)),
    device, "reg/control", beatBytes = beatBytes, concurrency = 1)

  override lazy val module = new AES128TLImpl
  class AES128TLImpl extends Impl {
    withClockAndReset(clock, reset) {
      val aes = Module(new AES128RegisterInterface)
      aes.io.clk   := clock
      aes.io.rst_n := !reset.asBool

      val key0   = RegInit(0.U(32.W)); val key1 = RegInit(0.U(32.W))
      val key2   = RegInit(0.U(32.W)); val key3 = RegInit(0.U(32.W))
      val data0  = RegInit(0.U(32.W)); val data1 = RegInit(0.U(32.W))
      val data2  = RegInit(0.U(32.W)); val data3 = RegInit(0.U(32.W))
      val ctrl   = RegInit(0.U(32.W))
      val busy   = RegInit(false.B);   val data_ready = RegInit(false.B)
      val out0   = RegInit(0.U(32.W)); val out1 = RegInit(0.U(32.W))
      val out2   = RegInit(0.U(32.W)); val out3 = RegInit(0.U(32.W))

      val s_idle :: s_write_key :: s_write_data :: s_start :: s_wait :: s_read :: Nil = Enum(6)
      val state = RegInit(s_idle); val step = RegInit(0.U(4.W))
      val addr_r = RegInit(0.U(6.W)); val wdata_r = RegInit(0.U(32.W))
      val we_r = RegInit(false.B);    val re_r = RegInit(false.B)

      aes.io.addr := addr_r; aes.io.wdata := wdata_r
      aes.io.we := we_r;     aes.io.re := re_r
      we_r := false.B;       re_r := false.B

      val ctrl_prev = RegNext(ctrl)
      val start = ctrl(0) && !ctrl_prev(0)

      switch(state) {
        is(s_idle) { when(start) { state := s_write_key; step := 0.U; busy := true.B; data_ready := false.B } }
        is(s_write_key) {
          we_r := true.B
          switch(step) {
            is(0.U) { addr_r := 0x00.U; wdata_r := key0; step := 1.U }
            is(1.U) { addr_r := 0x04.U; wdata_r := key1; step := 2.U }
            is(2.U) { addr_r := 0x08.U; wdata_r := key2; step := 3.U }
            is(3.U) { addr_r := 0x0C.U; wdata_r := key3; step := 0.U; state := s_write_data }
          }
        }
        is(s_write_data) {
          we_r := true.B
          switch(step) {
            is(0.U) { addr_r := 0x10.U; wdata_r := data0; step := 1.U }
            is(1.U) { addr_r := 0x14.U; wdata_r := data1; step := 2.U }
            is(2.U) { addr_r := 0x18.U; wdata_r := data2; step := 3.U }
            is(3.U) { addr_r := 0x1C.U; wdata_r := data3; step := 0.U; state := s_start }
          }
        }
        is(s_start) { we_r := true.B; addr_r := 0x20.U; wdata_r := 1.U; state := s_wait }
        is(s_wait) {
          re_r := true.B; addr_r := 0x24.U
          when(aes.io.rdata(1)) { state := s_read; step := 0.U }
        }
        is(s_read) {
          re_r := true.B
          switch(step) {
            is(0.U) { addr_r := 0x28.U; step := 1.U }
            is(1.U) { out0 := aes.io.rdata; addr_r := 0x2C.U; step := 2.U }
            is(2.U) { out1 := aes.io.rdata; addr_r := 0x30.U; step := 3.U }
            is(3.U) { out2 := aes.io.rdata; addr_r := 0x34.U; step := 4.U }
            is(4.U) { out3 := aes.io.rdata; state := s_idle; busy := false.B; data_ready := true.B }
          }
        }
      }

      val stat = Cat(0.U(30.W), data_ready, busy)
      node.regmap(
        0x00 -> Seq(RegField(32, key0)),   0x04 -> Seq(RegField(32, key1)),
        0x08 -> Seq(RegField(32, key2)),   0x0C -> Seq(RegField(32, key3)),
        0x10 -> Seq(RegField(32, data0)),  0x14 -> Seq(RegField(32, data1)),
        0x18 -> Seq(RegField(32, data2)),  0x1C -> Seq(RegField(32, data3)),
        0x20 -> Seq(RegField(32, ctrl)),
        0x24 -> Seq(RegField.r(32, stat)),
        0x28 -> Seq(RegField.r(32, out0)), 0x2C -> Seq(RegField.r(32, out1)),
        0x30 -> Seq(RegField.r(32, out2)), 0x34 -> Seq(RegField.r(32, out3))
      )
    }
  }
}

// ── Wrapper AXI4 ──────────────────────────────────────────────
class AES128AXI4(params: AES128Params, beatBytes: Int)(implicit p: Parameters)
  extends ClockSinkDomain(ClockSinkParameters())(p) {

  val device = new SimpleDevice("aes128", Seq("ucbbar,aes128"))
  val node = AXI4RegisterNode(
    AddressSet(params.address, 0x3F),
    beatBytes = beatBytes, concurrency = 1)
  ResourceBinding { Resource(device, "reg").bind(ResourceAddress(params.address)) }

  override lazy val module = new AES128AXI4Impl
  class AES128AXI4Impl extends Impl {
    withClockAndReset(clock, reset) {
      val aes = Module(new AES128RegisterInterface)
      aes.io.clk   := clock
      aes.io.rst_n := !reset.asBool

      val key0   = RegInit(0.U(32.W)); val key1 = RegInit(0.U(32.W))
      val key2   = RegInit(0.U(32.W)); val key3 = RegInit(0.U(32.W))
      val data0  = RegInit(0.U(32.W)); val data1 = RegInit(0.U(32.W))
      val data2  = RegInit(0.U(32.W)); val data3 = RegInit(0.U(32.W))
      val ctrl   = RegInit(0.U(32.W))
      val busy   = RegInit(false.B);   val data_ready = RegInit(false.B)
      val out0   = RegInit(0.U(32.W)); val out1 = RegInit(0.U(32.W))
      val out2   = RegInit(0.U(32.W)); val out3 = RegInit(0.U(32.W))

      val s_idle :: s_write_key :: s_write_data :: s_start :: s_wait :: s_read :: Nil = Enum(6)
      val state = RegInit(s_idle); val step = RegInit(0.U(4.W))
      val addr_r = RegInit(0.U(6.W)); val wdata_r = RegInit(0.U(32.W))
      val we_r = RegInit(false.B);    val re_r = RegInit(false.B)

      aes.io.addr := addr_r; aes.io.wdata := wdata_r
      aes.io.we := we_r;     aes.io.re := re_r
      we_r := false.B;       re_r := false.B

      val ctrl_prev = RegNext(ctrl)
      val start = ctrl(0) && !ctrl_prev(0)

      switch(state) {
        is(s_idle) { when(start) { state := s_write_key; step := 0.U; busy := true.B; data_ready := false.B } }
        is(s_write_key) {
          we_r := true.B
          switch(step) {
            is(0.U) { addr_r := 0x00.U; wdata_r := key0; step := 1.U }
            is(1.U) { addr_r := 0x04.U; wdata_r := key1; step := 2.U }
            is(2.U) { addr_r := 0x08.U; wdata_r := key2; step := 3.U }
            is(3.U) { addr_r := 0x0C.U; wdata_r := key3; step := 0.U; state := s_write_data }
          }
        }
        is(s_write_data) {
          we_r := true.B
          switch(step) {
            is(0.U) { addr_r := 0x10.U; wdata_r := data0; step := 1.U }
            is(1.U) { addr_r := 0x14.U; wdata_r := data1; step := 2.U }
            is(2.U) { addr_r := 0x18.U; wdata_r := data2; step := 3.U }
            is(3.U) { addr_r := 0x1C.U; wdata_r := data3; step := 0.U; state := s_start }
          }
        }
        is(s_start) { we_r := true.B; addr_r := 0x20.U; wdata_r := 1.U; state := s_wait }
        is(s_wait) {
          re_r := true.B; addr_r := 0x24.U
          when(aes.io.rdata(1)) { state := s_read; step := 0.U }
        }
        is(s_read) {
          re_r := true.B
          switch(step) {
            is(0.U) { addr_r := 0x28.U; step := 1.U }
            is(1.U) { out0 := aes.io.rdata; addr_r := 0x2C.U; step := 2.U }
            is(2.U) { out1 := aes.io.rdata; addr_r := 0x30.U; step := 3.U }
            is(3.U) { out2 := aes.io.rdata; addr_r := 0x34.U; step := 4.U }
            is(4.U) { out3 := aes.io.rdata; state := s_idle; busy := false.B; data_ready := true.B }
          }
        }
      }

      val stat = Cat(0.U(30.W), data_ready, busy)
      node.regmap(
        0x00 -> Seq(RegField(32, key0)),   0x04 -> Seq(RegField(32, key1)),
        0x08 -> Seq(RegField(32, key2)),   0x0C -> Seq(RegField(32, key3)),
        0x10 -> Seq(RegField(32, data0)),  0x14 -> Seq(RegField(32, data1)),
        0x18 -> Seq(RegField(32, data2)),  0x1C -> Seq(RegField(32, data3)),
        0x20 -> Seq(RegField(32, ctrl)),
        0x24 -> Seq(RegField.r(32, stat)),
        0x28 -> Seq(RegField.r(32, out0)), 0x2C -> Seq(RegField.r(32, out1)),
        0x30 -> Seq(RegField.r(32, out2)), 0x34 -> Seq(RegField.r(32, out3))
      )
    }
  }
}

// ── Trait ─────────────────────────────────────────────────────
trait CanHavePeripheryAES128 { this: BaseSubsystem =>
  private val portName = "aes128"
  private val pbus = locateTLBusWrapper(PBUS)
  val aes128 = p(AES128Key) match {
    case Some(params) => {
      if (params.useAXI4) {
        val aes = LazyModule(new AES128AXI4(params, pbus.beatBytes)(p))
        aes.clockNode := pbus.fixedClockNode
        pbus.coupleTo(portName) {
          aes.node :=
          AXI4Buffer() :=
          TLToAXI4() :=
          TLFragmenter(pbus.beatBytes, pbus.blockBytes, holdFirstDeny = true) := _
        }
        Some(aes)
      } else {
        val aes = LazyModule(new AES128TL(params, pbus.beatBytes)(p))
        aes.clockNode := pbus.fixedClockNode
        pbus.coupleTo(portName) {
          aes.node := TLFragmenter(pbus.beatBytes, pbus.blockBytes) := _
        }
        Some(aes)
      }
    }
    case None => None
  }
}

// ── Config fragments ──────────────────────────────────────────
class WithAES128(useAXI4: Boolean = true, useBlackBox: Boolean = true) extends Config((site, here, up) => {
  case AES128Key => Some(AES128Params(useAXI4 = useAXI4, useBlackBox = useBlackBox))
})

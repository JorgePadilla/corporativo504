require "test_helper"

class DineroTest < ActiveSupport::TestCase
  test "lempiras" do
    assert_equal "L 85.50", Dinero.lempiras(8_550)
    assert_equal "L 0.05", Dinero.lempiras(5)
    assert_equal "L 0.00", Dinero.lempiras(0)
    assert_equal "L 1,234.56", Dinero.lempiras(123_456)
    assert_equal "L 1,000,000.00", Dinero.lempiras(100_000_000)
    assert_equal "-L 12.00", Dinero.lempiras(-1_200)
    assert_equal "—", Dinero.lempiras(nil)
  end

  test "solo enteros" do
    assert_raises(TypeError) { Dinero.lempiras(85.5) }
    assert_raises(TypeError) { Dinero.lempiras("8550") }
  end
end

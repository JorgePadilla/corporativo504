require "test_helper"

class DineroHelperTest < ActionView::TestCase
  test "lempiras y cantidad en vistas" do
    assert_equal "L 85.50", lempiras(8_550)
    assert_equal "L 1,234.56", lempiras(123_456)
    assert_equal "1.5 LB", cantidad(1_500, unidad: "LB")
  end
end

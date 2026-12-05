require "rails_helper"

RSpec.describe Health::Methodology do
  describe ".status_for" do
    it "maps score bands deterministically" do
      expect(described_class.status_for(nil)).to eq("unavailable")
      expect(described_class.status_for(85)).to eq("healthy")
      expect(described_class.status_for(84)).to eq("solid")
      expect(described_class.status_for(70)).to eq("solid")
      expect(described_class.status_for(69)).to eq("needs_attention")
      expect(described_class.status_for(55)).to eq("needs_attention")
      expect(described_class.status_for(54)).to eq("at_risk")
    end
  end

  describe ".grade_for" do
    it "uses the documented grade boundaries" do
      expect(described_class.grade_for(nil)).to eq("N/A")
      expect(described_class.grade_for(90)).to eq("A")
      expect(described_class.grade_for(89)).to eq("B")
      expect(described_class.grade_for(80)).to eq("B")
      expect(described_class.grade_for(70)).to eq("C")
      expect(described_class.grade_for(60)).to eq("D")
      expect(described_class.grade_for(59)).to eq("F")
    end
  end

  describe ".confidence_for" do
    it "uses coverage bands" do
      expect(described_class.confidence_for(100)).to eq("high")
      expect(described_class.confidence_for(85)).to eq("high")
      expect(described_class.confidence_for(84)).to eq("medium")
      expect(described_class.confidence_for(65)).to eq("medium")
      expect(described_class.confidence_for(64)).to eq("low")
      expect(described_class.confidence_for(40)).to eq("low")
      expect(described_class.confidence_for(39)).to eq("none")
    end
  end

  it "has weights that sum to 100" do
    expect(described_class::TOTAL_WEIGHT).to eq(100)
    expect(described_class::CATEGORIES.sum { |category| category[:weight] }).to eq(100)
  end
end

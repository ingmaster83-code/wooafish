# frozen_string_literal: true
# 우아낚시 시군구 · 시군구×유형 · 어종 페이지 설정
require_relative 'hub_common'

module WooaHubSite
  # 표기가 제각각인 어종명을 대표 이름으로 모은다
  ALIAS = {
    '붕어류' => '붕어', '떡붕어' => '붕어', '잉어류' => '잉어', '이스라엘잉어' => '향어', '향어류' => '향어',
    '돔류' => '돔', '도미' => '돔', '볼락류' => '볼락', '조피볼락' => '우럭', '넙치' => '광어',
    '장어류' => '장어', '뱀장어' => '장어', '붕장어' => '장어', '농어류' => '농어', '점농어' => '농어', '활점농어' => '농어',
    '메기류' => '메기', '민어류' => '민어', '감섬돔' => '감성돔', '감성동' => '감성돔', '강성돔' => '감성돔', '참동' => '참돔',
    '강도다리' => '도다리', '잉어 외' => '잉어'
  }.freeze
  GENERIC = /기타|해면어류|해수어|잡어|양어|민물고기|내수면/.freeze
  MIN_SPECIES = 5

  def self.species_of(spot)
    Array(spot['species']).flat_map { |s| s == '붕어잉어' ? %w[붕어 잉어] : [s.to_s.strip] }
                          .reject { |s| s.empty? || s =~ GENERIC }
                          .map { |s| ALIAS.fetch(s, s) }.uniq
  end

  class Generator < Jekyll::Generator
    safe true
    priority :low

    def generate(site)
      raw = site.data['fishing_spots']
      return unless raw&.any?

      items = raw.map do |f|
        sp = WooaHubSite.species_of(f)
        { name: f['spotName'], url: "/spot/#{f['slug']}/", sido: f['region'], sido_slug: f['regionSlug'],
          city: f['city'].to_s, cat: f['typeLabel'], cat_slug: f['typeSlug'], addr: f['address'],
          phone: f['phone'].to_s.empty? ? f['manageTel'] : f['phone'], lat: f['lat'], lng: f['lng'],
          extra: sp.empty? ? '' : "어종: #{sp.first(6).join(', ')}", species: sp, raw: f }
      end

      n = WooaHub::Builder.new(site, items, conf).build
      s = species_pages(site, items)
      Jekyll.logger.info 'HubGenerator:', "시군구·유형 페이지 #{n}개, 어종 페이지 #{s}개"
    end

    private

    def conf
      {
        noun: '낚시터',
        cat_label: '유형',
        combo_label: ->(cat) { cat.start_with?('기타') ? '실내·기타 낚시터' : "#{cat} 낚시터" },
        source: '행정안전부 전국낚시터정보표준데이터 기준입니다. 요금·운영 여부·조황은 바뀔 수 있으니 방문 전 낚시터나 관리 기관에 확인하세요.',
        stats: method(:stats),
        sigungu_faq: method(:sigungu_faq),
        combo_faq: method(:combo_faq)
      }
    end

    def stats(list)
      lines = []
      species = WooaHub.tally(list.flat_map { |i| i[:species] }).first(8)
      lines << "많이 낚이는 어종: #{species.map { |s, n| "#{s} #{n}곳" }.join(', ')}" unless species.empty?
      fee = list.count { |i| !i[:raw]['fee'].to_s.empty? }
      lines << "이용요금 정보가 있는 곳: #{fee}곳" if fee.positive?
      conv = WooaHub.tally(list.flat_map { |i| Array(i[:raw]['convenience']) }).first(5)
      lines << "편의시설: #{conv.map { |c, n| "#{c} #{n}곳" }.join(', ')}" unless conv.empty?
      return '' if lines.empty?

      %(<ul class="hub-facts">#{lines.map { |l| "<li>#{WooaHub.h(l)}</li>" }.join}</ul>)
    end

    def sigungu_faq(_sido, city, list, cats)
      species = WooaHub.tally(list.flat_map { |i| i[:species] }).first(5)
      faq = [["#{city}에는 낚시터가 몇 곳 있나요?", "공공데이터 기준 #{list.size}곳입니다. #{cats.map { |c, n| "#{c} #{n}곳" }.join(', ')}입니다."]]
      faq << ["#{city}에서는 어떤 어종을 낚을 수 있나요?", "등록 정보에 많이 적힌 어종은 #{species.map(&:first).join(', ')}입니다. 계절과 상황에 따라 다를 수 있습니다."] unless species.empty?
      faq << ['낚시 전에 확인할 것은?', '낚시 금지구역과 금어기·금지체장, 이용요금, 안전장비 착용 여부를 확인하세요.']
    end

    def combo_faq(_sido, city, cat, list, near)
      names = list.first(5).map { |i| i[:name] }.join(', ')
      faq = [["#{city}의 #{cat} 낚시터는 몇 곳인가요?", "#{list.size}곳이 확인됩니다. #{names}#{list.size > 5 ? ' 등' : ''}입니다."]]
      unless near.empty?
        d, i = near.first
        faq << ["#{city} 밖에서 가까운 곳은 어디인가요?", "#{i[:sido]} #{i[:city]}의 #{i[:name]}이(가) #{city} 중심에서 직선거리 약 #{d.round(1)}km입니다."]
      end
      faq << ['낚시 전에 확인할 것은?', '낚시 금지구역과 금어기·금지체장, 이용요금, 안전장비 착용 여부를 확인하세요.']
    end

    def species_pages(site, items)
      by = {}
      items.each { |i| i[:species].each { |s| (by[s] ||= []) << i } }
      by = by.select { |_, l| l.size >= MIN_SPECIES }.sort_by { |s, l| [-l.size, s] }.to_h
      return 0 if by.empty?

      links = by.map { |s, l| [s, l.size, "/species/#{WooaHub.slugify(s)}/"] }
      by.each do |name, list|
        sidos = WooaHub.tally(list.map { |i| i[:sido] })
        types = WooaHub.tally(list.map { |i| i[:cat] })
        body = +%(<nav class="breadcrumb"><a href="/">홈</a><span>›</span><a href="/species/">어종별</a><span>›</span><span>#{WooaHub.h(name)}</span></nav>)
        body << %(<div class="hub-header"><h1>#{WooaHub.h(name)} 낚시터</h1><p>전국 #{list.size}곳</p></div>)
        body << %(<p class="hub-lead">#{WooaHub.h("공공데이터에 #{name} 어종이 등록된 낚시터는 #{list.size}곳입니다. 지역별로는 #{sidos.first(3).map { |s, n| "#{s} #{n}곳" }.join(', ')} 순이고, 유형은 #{types.first(3).map { |t, n| "#{t} #{n}곳" }.join(', ')}입니다.")}</p>)
        body << WooaHub::AD
        shown = 0
        sidos.each do |sido, n|
          group = list.select { |i| i[:sido] == sido }.sort_by { |i| [i[:city], i[:name].to_s] }
          body << %(<div class="hub-section"><h2>#{WooaHub.h(sido)} #{n}곳</h2><div class="hub-grid">)
          group.each { |i| body << WooaHub.card(i, with_city: true) }
          body << '</div></div>'
          before = shown
          shown += n
          body << WooaHub::AD if before / 40 != shown / 40
        end
        body << %(<div class="hub-section"><h2>다른 어종</h2>#{WooaHub.chips(links.reject { |l| l[0] == name })}</div>)
        body << WooaHub.faq([
          ["#{name} 낚시터는 어느 지역에 많나요?", "#{sidos.first(3).map { |s, c| "#{s} #{c}곳" }.join(', ')} 순입니다."],
          ["#{name} 금어기나 금지체장이 있나요?", '어종에 따라 금어기·금지체장이 정해진 경우가 있습니다. 출조 전에 해양수산부 등 공식 안내를 확인하세요.']
        ])
        body << %(<p class="hub-note">행정안전부 전국낚시터정보표준데이터에 적힌 어종 기준입니다. 실제 조황은 다를 수 있습니다.</p>)
        site.pages << WooaHub::Page.new(site, "species/#{WooaHub.slugify(name)}", "#{name} 낚시터 #{list.size}곳 - 지역별 위치·요금",
                                        "#{name} 낚시터 #{list.size}곳을 지역별로 정리. #{sidos.first(3).map(&:first).join('·')} 등.", body)
      end

      index = +%(<nav class="breadcrumb"><a href="/">홈</a><span>›</span><span>어종별</span></nav>)
      index << %(<div class="hub-header"><h1>어종별 낚시터</h1><p>#{links.size}개 어종</p></div>)
      index << %(<p class="hub-lead">낚고 싶은 어종을 고르면 그 어종이 등록된 전국 낚시터를 지역별로 볼 수 있습니다.</p>)
      index << WooaHub::AD
      index << WooaHub.chips(links)
      site.pages << WooaHub::Page.new(site, 'species', '어종별 낚시터 찾기 - 붕어·우럭·광어', '붕어, 잉어, 우럭 등 어종별 전국 낚시터 목록.', index)
      by.size + 1
    end
  end
end

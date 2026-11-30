# frozen_string_literal: true

require 'test_helper'

class ExportToXlsNewslettersTest < ActiveSupport::TestCase
  setup do
    @subscribers = [{ email: 'zoe.martin@exemple.fr', created_at: Time.zone.local(2026, 3, 2, 9, 30) },
                    { email: 'albert.durand@exemple.fr', created_at: Time.zone.local(2026, 1, 15, 14, 0) }]
  end

  test 'aucune newsletter donne un classeur réduit à sa ligne d’en-tête' do
    assert_equal 1, feuille_des_newsletters([]).rows.count
  end

  test 'chaque newsletter occupe une ligne, sous l’en-tête' do
    assert_equal @subscribers.count + 1, feuille_des_newsletters(@subscribers).rows.count
  end

  test 'le classeur des newsletters porte deux colonnes' do
    assert_equal 2, feuille_des_newsletters(@subscribers).row(0).size
  end

  test 'l’email et la date de création sont écrits dans leurs colonnes' do
    feuille = feuille_des_newsletters(@subscribers)

    assert_equal 'zoe.martin@exemple.fr', cellule_sous_entete(feuille, 'Email')
    assert_equal I18n.l(Time.zone.local(2026, 3, 2, 9, 30)), cellule_sous_entete(feuille, 'Créé_le')
  end

  private

  def feuille_des_newsletters(newsletters)
    Spreadsheet.open(StringIO.new(ExportToXls::Newsletters.call(newsletters))).worksheet(0)
  end

  def cellule_sous_entete(feuille, entete)
    feuille.row(1)[feuille.row(0).index(entete)]
  end
end

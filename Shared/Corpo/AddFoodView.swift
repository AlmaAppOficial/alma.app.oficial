//
//  AddFoodView.swift
//  Corpo & Alma
//
//  Fluxo "+" da Dieta — busca de alimento, quantidade e cálculo de macros.
//  Aceita `defaultMealType` para abrir já posicionado na refeição correta.
//

import SwiftUI

// MARK: - AddFoodView

struct AddFoodView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var search = ""
    @State private var selected: FoodItem?
    @State private var grams: Double = 100
    @State private var mealType: MealType
    @State private var showScanner = false
    // [2026-11-27] Fase 4 — atalhos do topo.
    @State private var mostrarDitado = false
    @State private var mostrarFotoDoPrato = false
    @State private var mostrarPaywall = false
    /// [2026-11-27] Texto ditado esperando a análise da IA. A tela de análise
    /// só abre depois que a caixa de ditado termina de fechar (`onDismiss`):
    /// duas folhas trocando ao mesmo tempo, o SwiftUI descarta a segunda.
    @State private var textoParaIA: String?
    /// [2026-11-27, correção] Era um `Bool` + o texto lido de fora. A folha
    /// abria com o texto ainda vazio (o SwiftUI monta o conteúdo com o estado
    /// antigo), a análise recebia "" e respondia "Não entendi o que foi dito" —
    /// foi o que o Felipe viu no aparelho. Agora o texto VIAJA dentro do item
    /// que abre a folha: não existe folha aberta sem texto.
    @State private var analiseDitada: TextoDitado?

    private struct TextoDitado: Identifiable {
        let id = UUID()
        let texto: String
    }

    /// A IA entra no ditado para quem pode usá-la; para os demais o ditado
    /// continua sendo o que era — texto no campo de busca, que é grátis.
    private var ditadoComIA: Bool {
        CorpoAcesso.scanDeAlimentoDisponivel && CorpoAcesso.podeUsarIA(model)
    }
    @State private var notFoundCode: String?
    @State private var showCustomForm = false
    @State private var customFormBarcode: String?   // [F3] pré-preenche o cadastro manual
    /// [2026-08-13] Produto que EXISTE na base mas está sem os valores
    /// nutricionais. É um caso diferente de "não encontrado" e precisa de uma
    /// conversa diferente: aqui o app já sabe o nome e a marca.
    @State private var semNutrientes: CachedProduct?
    @State private var customFormNome: String?
    @State private var customFormMarca: String?
    @State private var lookingUp = false            // [F3] consultando a Open Food Facts
    @State private var lookupError: String?         // [F3] offline / erro da base

    /// Abre o seletor já posicionado na refeição correta (café, almoço, lanche, jantar).
    init(defaultMealType: MealType = .cafe) {
        _mealType = State(initialValue: defaultMealType)
    }

    private var results: [FoodItem] {
        // [F3] alimentos do usuário aparecem junto do catálogo embutido
        let all = model.userFoods.map(\.asFoodItem) + foodDatabase
        guard !search.isEmpty else { return all }
        return all.filter {
            $0.name.localizedCaseInsensitiveContains(search) ||
            ($0.brand?.localizedCaseInsensitiveContains(search) ?? false)
        }
    }

    // [F3] Código lido → cadastro do usuário/cache/catálogo → Open Food Facts → cadastro manual.
    private func resolveBarcode(_ code: String) {
        if let food = model.food(forBarcode: code) {
            withAnimation { selected = food; grams = 100 }
            return
        }
        lookingUp = true
        lookupError = nil
        Task {
            defer { lookingUp = false }
            do {
                let product = try await OpenFoodFactsService.lookup(code)
                // [2026-08-13] `asFoodItem` é `nil` quando a base não tem a
                // energia do produto — cadastro incompleto é comum no catálogo
                // brasileiro. Antes disso, o alimento entrava na dieta valendo
                // 0 kcal e encolhia o total do dia em silêncio. Agora o app diz
                // o que sabe (nome, marca) e pede o que falta.
                if let item = product.asFoodItem {
                    withAnimation { selected = item; grams = 100 }
                } else {
                    semNutrientes = product
                }
            } catch ProductLookupError.notFound {
                notFoundCode = code
            } catch let e as ProductLookupError {
                lookupError = e.errorDescription
            } catch {
                lookupError = ProductLookupError.badResponse.errorDescription
            }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if showCustomForm {
                    CustomFoodForm(mealType: mealType, barcode: customFormBarcode,
                                   nomeInicial: customFormNome,
                                   marcaInicial: customFormMarca) { dismiss() }
                } else if let food = selected {
                    quantityForm(food)
                } else {
                    searchList
                }
            }
            .overlay {
                if lookingUp {
                    ZStack {
                        Color.black.opacity(0.25).ignoresSafeArea()
                        VStack(spacing: 10) {
                            ProgressView()
                            Text("Buscando produto…").font(.caption).foregroundStyle(Theme.inkSoft)
                        }
                        .padding(24)
                        .background(Theme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous))
                    }
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(showCustomForm ? "Alimento personalizado" : (selected == nil ? "Adicionar alimento" : "Quantidade"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(selected == nil && !showCustomForm ? "Cancelar" : "Voltar") {
                        if showCustomForm { showCustomForm = false }
                        else if selected == nil { dismiss() }
                        else { selected = nil }
                    }
                }
            }
            // [2026-11-27] Ditado: só transcreve. O texto cai no campo de
            // busca e a pessoa escolhe o alimento na lista — nenhuma IA
            // separa itens aqui.
            // [2026-11-27, à tarde] O Felipe testou e ditou quatro alimentos de
            // uma vez; a busca por nome não acha uma frase. Agora, para quem
            // tem a IA, o texto vai para análise: ela separa os itens, estima
            // os macros e a pessoa confere antes de registrar.
            .sheet(isPresented: $mostrarDitado, onDismiss: {
                if let texto = textoParaIA {
                    textoParaIA = nil
                    analiseDitada = TextoDitado(texto: texto)
                }
            }) {
                if ditadoComIA {
                    CaixaDeDitado(titulo: "Ditar alimento", textoInicial: "",
                                  rotuloDoBotao: "Analisar com IA",
                                  nota: "Ao tocar em Analisar com IA, este texto é enviado à IA para separar os alimentos e estimar os macronutrientes.") {
                        textoParaIA = $0
                    }
                } else {
                    CaixaDeDitado(titulo: "Ditar alimento", textoInicial: search) { search = $0 }
                }
            }
            .sheet(item: $analiseDitada) { ditado in
                FoodScanView(textoDitado: ditado.texto)
            }
            .sheet(isPresented: $mostrarFotoDoPrato) { FoodScanView() }
            .sheet(isPresented: $mostrarPaywall) { PaywallDoCorpo() }
            .sheet(isPresented: $showScanner) {
                BarcodeScannerView { code in
                    showScanner = false
                    resolveBarcode(code)   // [F3] catálogo → Open Food Facts → cadastro manual
                }
                .ignoresSafeArea()
            }
            .alert("Produto não encontrado", isPresented: Binding(
                get: { notFoundCode != nil },
                set: { if !$0 { notFoundCode = nil } }
            )) {
                Button("Cadastrar manualmente") {
                    customFormBarcode = notFoundCode
                    customFormNome = nil
                    customFormMarca = nil
                    notFoundCode = nil
                    withAnimation { showCustomForm = true }
                }
                Button("Agora não", role: .cancel) {}
            } message: {
                Text("O código \(notFoundCode ?? "") não está na base de produtos. Cadastre com nome, marca e macros — fica salvo para a próxima leitura.")
            }
            // [2026-08-13] Produto encontrado, mas sem valores nutricionais na
            // base. Antes ele entrava direto na dieta valendo 0 kcal.
            .alert("Sem valores nutricionais", isPresented: Binding(
                get: { semNutrientes != nil },
                set: { if !$0 { semNutrientes = nil } }
            )) {
                Button("Completar cadastro") {
                    customFormBarcode = semNutrientes?.barcode
                    customFormNome = semNutrientes?.name
                    customFormMarca = semNutrientes?.brand
                    semNutrientes = nil
                    withAnimation { showCustomForm = true }
                }
                Button("Agora não", role: .cancel) {}
            } message: {
                Text("Achamos \(semNutrientes?.name ?? "o produto") na base, mas ela não tem as calorias deste item. Complete os valores do rótulo — fica salvo para a próxima leitura.")
            }
            .alert("Não foi possível consultar", isPresented: Binding(
                get: { lookupError != nil },
                set: { if !$0 { lookupError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(lookupError ?? "")
            }
        }
    }

    private func atalho(_ rotulo: String, _ icone: String, acao: @escaping () -> Void) -> some View {
        Button(action: acao) {
            VStack(spacing: 6) {
                Image(systemName: icone).font(.title3)
                Text(rotulo)
                    .font(.caption2.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .foregroundStyle(Theme.primary)
            .frame(maxWidth: .infinity, minHeight: 64)
            .padding(.vertical, 6)
            .background(Theme.primary.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Lista com busca

    private var searchList: some View {
        ScrollView {
            VStack(spacing: 10) {
                // [2026-11-27] Fase 4: fileira de atalhos. O leitor de código
                // de barras era só um ícone dentro do campo de busca; agora
                // tem nome, ao lado da foto do prato e do microfone.
                HStack(spacing: 10) {
                    atalho("Código de barras", "barcode.viewfinder") { showScanner = true }
                    // Só existe se a IA existir no build — mesma regra do
                    // botão "Escanear com IA" da Dieta.
                    if CorpoAcesso.scanDeAlimentoDisponivel {
                        atalho("Foto do prato", "camera.fill") {
                            if CorpoAcesso.podeUsarIA(model) { mostrarFotoDoPrato = true }
                            else { mostrarPaywall = true }
                        }
                    }
                    atalho("Microfone", "mic.fill") { mostrarDitado = true }
                }

                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.inkSoft)
                    TextField("Buscar alimento…", text: $search)
                }
                .padding(12)
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous))

                // Seletor de refeição — visível para trocar rapidamente
                Picker("Refeição", selection: $mealType) {
                    ForEach(MealType.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                // Botão alimento personalizado
                Button { withAnimation { showCustomForm = true } } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "plus.square.fill")
                            .font(.title2)
                            .foregroundStyle(Theme.primary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Adicionar alimento personalizado")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.primary)
                            Text("Informe kcal, proteína, carbo e gordura")
                                .font(.caption)
                                .foregroundStyle(Theme.inkSoft)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Theme.inkSoft)
                    }
                    .padding(12)
                    .background(Theme.primary.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous))
                }
                .buttonStyle(.plain)

                if results.isEmpty && !search.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "fork.knife.circle")
                            .font(.system(size: 44))
                            .foregroundStyle(Theme.inkSoft.opacity(0.6))
                        Text("Nenhum alimento encontrado")
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSoft)
                        Text("Use o botão acima para cadastrar com macros personalizados.")
                            .font(.caption)
                            .foregroundStyle(Theme.inkSoft)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 40)
                }

                ForEach(results) { food in
                    Button { withAnimation { selected = food; grams = 100 } } label: {
                        HStack(spacing: 12) {
                            Text(food.emoji).font(.title2)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(food.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.ink)
                                // A base também diz a unidade: um leite listado
                                // como "61 kcal · 100 g" prometeria grama e
                                // abriria a tela seguinte em mililitro.
                                Text([food.brand, "\(food.kcalPer100) kcal · \(food.unidade.cem)"]
                                        .compactMap { $0 }.joined(separator: " · "))
                                    .font(.caption)
                                    .foregroundStyle(Theme.inkSoft)
                            }
                            Spacer()
                            Image(systemName: "plus.circle.fill").foregroundStyle(Theme.primary)
                        }
                        .padding(12)
                        .background(Theme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
        }
    }

    // MARK: - Formulário de quantidade

    private func quantityForm(_ food: FoodItem) -> some View {
        let f = grams / 100.0
        let kcal: Int = Int((Double(food.kcalPer100) * f).rounded())
        let prot: Int = Int((Double(food.proteinPer100) * f).rounded())
        let carb: Int = Int((Double(food.carbsPer100) * f).rounded())
        let fat:  Int = Int((Double(food.fatPer100) * f).rounded())
        let gramsInt: Int = Int(grams)
        // [2026-08-12] UMA quantidade, um texto, três lugares que o mostram —
        // mesmo desenho do `let gramas` do `FoodScanView.resultSection`. A
        // unidade vem do alimento, nunca de um palpite sobre o nome dele, e
        // nunca digitada de novo aqui: era assim que a letra "g" acabava colada
        // em número que representa mililitro.
        let quantoTexto = textoDaQuantidade(gramsInt, food.unidade)

        return ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 6) {
                    Text(food.emoji).font(.system(size: 48))
                    Text(food.name)
                        .font(.title3.bold())
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.center)
                    if let brand = food.brand, !brand.isEmpty {
                        Text(brand)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.primary)
                    }
                }
                .padding(.top, 8)

                // Total calculado
                VStack(spacing: 4) {
                    Text("\(kcal)")
                        .font(.system(size: 44, weight: .bold))
                        .foregroundStyle(Theme.coral)
                    Text("kcal em \(quantoTexto)")
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSoft)
                }
                .frame(maxWidth: .infinity)
                .cardStyle()

                // Slider de quantidade
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Quantidade").font(.headline).foregroundStyle(Theme.ink)
                        Spacer()
                        Text(quantoTexto).font(.headline.bold()).foregroundStyle(Theme.primary)
                    }
                    Slider(value: $grams, in: 10...500, step: 10).tint(Theme.primary)
                }
                .cardStyle()

                // Macros calculados
                HStack(spacing: 12) {
                    macro("Proteína", prot, Theme.primary)
                    macro("Carbo", carb, Theme.gold)
                    macro("Gordura", fat, Theme.azure)
                }

                // Refeição
                Picker("Refeição", selection: $mealType) {
                    ForEach(MealType.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                Button {
                    model.addFood(food, quantidade: gramsInt, to: mealType)
                    dismiss()
                } label: {
                    Label("Adicionar à \(mealType.rawValue)", systemImage: "checkmark")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Theme.primary)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous))
                }
            }
            .padding(20)
        }
    }

    private func macro(_ label: String, _ value: Int, _ tint: Color) -> some View {
        VStack(spacing: 4) {
            Text("\(value) g").font(.title3.bold()).foregroundStyle(tint)
            Text(label).font(.caption).foregroundStyle(Theme.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .cardStyle(padding: 14)
    }
}

// MARK: - Formulário de alimento personalizado

struct CustomFoodForm: View {
    @EnvironmentObject var model: AppModel
    let mealType: MealType
    /// [F3] Código de barras vindo do scanner (produto não encontrado na base).
    let barcode: String?
    let onDone: () -> Void

    @State private var name = ""
    @State private var brand = ""   // [F3] marca/fabricante (opcional)
    @State private var kcal = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fat = ""
    /// [2026-08-06] O peso da porção a que os números acima se referem.
    ///
    /// Nasce "100" porque com 100 a conversão para 100 g é a identidade: quem
    /// não olhar este campo recebe exatamente o comportamento antigo. Uma
    /// correção não pode criar um erro novo para quem ignorou a mudança.
    @State private var porcaoG = "100"
    /// [2026-08-12] Grama ou mililitro — ESCOLHA da pessoa, nunca dedução.
    ///
    /// Nasce em `.grama` porque era a única unidade que existia até aqui: quem
    /// não encostar neste controle recebe exatamente o comportamento antigo,
    /// pelo mesmo motivo que `porcaoG` nasce "100". Uma correção não pode criar
    /// um erro novo para quem ignorou a mudança.
    @State private var unidade: Unidade = .grama
    @State private var selectedMeal: MealType
    @State private var showError = false

    /// [2026-08-13] `nomeInicial`/`marcaInicial` chegam quando a Open Food
    /// Facts conhece o produto mas não tem os valores nutricionais dele: o app
    /// já sabe o nome e a marca, e refazer isso à mão seria pedir duas vezes.
    /// Ambos têm padrão `nil` — os call sites antigos seguem iguais.
    init(mealType: MealType, barcode: String? = nil,
         nomeInicial: String? = nil, marcaInicial: String? = nil,
         onDone: @escaping () -> Void) {
        self.mealType = mealType
        self.barcode = barcode
        self.onDone = onDone
        _selectedMeal = State(initialValue: mealType)
        _name = State(initialValue: nomeInicial ?? "")
        _brand = State(initialValue: marcaInicial ?? "")
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty &&
        Int(kcal) != nil &&
        Int(protein) != nil &&
        Int(carbs) != nil &&
        Int(fat) != nil &&
        (Int(porcaoG) ?? 0) > 0
    }

    /// [2026-08-06] CONVERSÃO DA UNIDADE — o conserto.
    ///
    /// O formulário pergunta os macros POR PORÇÃO (é assim que a pessoa pensa
    /// numa marmita) e o `StoredFood` guarda POR 100 G (é assim que o resto do
    /// app calcula). Até hoje os mesmos números iam para os dois lugares, sem
    /// conversão nenhuma: uma marmita de 600 kcal virava 600 kcal POR 100 G, e
    /// a próxima leitura do código de barras a 350 g devolvia 2 100 kcal.
    ///
    /// Mesmo gênero do bug do scan de 05/08 — número mudando de unidade em
    /// silêncio, sem nada na tela denunciando.
    ///
    /// O arredondamento fica AQUI, no item de catálogo, e nunca no número que a
    /// pessoa digitou: o `Meal` recebe o valor por porção intacto.
    ///
    /// CUSTO, com o tamanho certo — [revisão 06/08] a versão anterior deste
    /// comentário dizia "um kcal de deriva" e subestimava o caso ruim:
    /// · em kcal a perda é desprezível — 600 em 350 g viram 171/100 g, que de
    ///   volta a 350 g dão 599;
    /// · em macro PEQUENO com porção GRANDE a perda é total — 1 g de gordura em
    ///   350 g dá 0,29/100 g, que num campo `Int` é **0**, e o macro some do
    ///   item de catálogo para sempre.
    ///
    /// Isso é limitação do campo ser `Int`, não da conversão, e vale para todo
    /// o `StoredFood`. Não arredondo para cima: inflar 0,29 para 1 seria
    /// inventar 3× de gordura em cada uso futuro. Quem for dar precisão a isto
    /// muda o tipo do campo, não esta função. Nada disso toca o `Meal` — o que
    /// entra no diário hoje continua sendo o número digitado.
    ///
    /// [2026-08-12] Serve igual para mililitro, e o nome ficou como estava de
    /// propósito: a conta é "regra de três para 100 unidades" e não depende de
    /// qual unidade é. Renomear para `converterPara100` sem mudar uma linha do
    /// corpo custaria diff em código provado por mutação em 06/08, em troca de
    /// nada. A unidade a que o número se refere viaja no `StoredFood.unidade`,
    /// que é onde ela tem de estar.
    static func converterPara100g(_ valorDaPorcao: Int, gramasDaPorcao: Int) -> Int {
        guard gramasDaPorcao > 0 else { return valorDaPorcao }
        return Int((Double(valorDaPorcao) * 100.0 / Double(gramasDaPorcao)).rounded())
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Nome
                VStack(alignment: .leading, spacing: 6) {
                    Text("Nome do alimento").font(.caption.weight(.semibold)).foregroundStyle(Theme.inkSoft)
                    TextField("Ex.: Pão caseiro, Marmita…", text: $name)
                        .padding(12)
                        .background(Theme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous))
                }

                // [F3] Marca (opcional) + código escaneado
                VStack(alignment: .leading, spacing: 6) {
                    Text("Marca / fabricante (opcional)").font(.caption.weight(.semibold)).foregroundStyle(Theme.inkSoft)
                    TextField("Ex.: Nestlé, Piracanjuba…", text: $brand)
                        .padding(12)
                        .background(Theme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous))
                    if let code = barcode {
                        Label("Código \(code) — este produto ficará salvo para a próxima leitura",
                              systemImage: "barcode")
                            .font(.caption2)
                            .foregroundStyle(Theme.inkSoft)
                    }
                }

                // [2026-08-06] O peso da porção vem ANTES dos macros, porque é
                // ele que dá sentido aos números seguintes. Sem esta pergunta o
                // formulário não tinha como saber de quanto a pessoa falava — e
                // chutava 100 g, em silêncio.
                VStack(alignment: .leading, spacing: 6) {
                    Text("Tamanho da porção").font(.caption.weight(.semibold)).foregroundStyle(Theme.inkSoft)

                    // [2026-08-12] O seletor vem ANTES do número, e não depois,
                    // porque é ele que dá sentido ao que se digita a seguir —
                    // mesmo raciocínio que pôs a porção antes dos macros em
                    // 06/08. Segmentado, e não um menu escondido: com duas
                    // opções, esconder uma seria transformar "escolha" em
                    // "padrão que ninguém vê", que é a adivinhação de volta com
                    // outro nome.
                    Picker("Unidade", selection: $unidade) {
                        ForEach(Unidade.allCases) { u in
                            Text(u == .grama ? "Gramas (g)" : "Mililitros (ml)").tag(u)
                        }
                    }
                    .pickerStyle(.segmented)

                    macroField(unidade == .grama ? "Ex.: 350" : "Ex.: 200",
                               text: $porcaoG, tint: Theme.primary)
                    Text("Os macros abaixo são desta porção. O alimento fica salvo convertido para \(unidade.cem), para a próxima vez.")
                        .font(.caption2)
                        .foregroundStyle(Theme.inkSoft)
                }

                // Grid de macros
                VStack(alignment: .leading, spacing: 6) {
                    // [revisão 06/08] Enquanto o campo está vazio no meio da
                    // digitação, o rótulo dizia "por porção de 0 g" — um número
                    // que não é verdade em tela, que é o gênero de coisa que
                    // este conserto existe para tirar do app. Sem número válido,
                    // o rótulo simplesmente não promete quantidade nenhuma.
                    Text((Int(porcaoG) ?? 0) > 0
                         ? "Macros (por porção de \(textoDaQuantidade(Int(porcaoG) ?? 0, unidade)))"
                         : "Macros (por porção)")
                        .font(.caption.weight(.semibold)).foregroundStyle(Theme.inkSoft)
                    HStack(spacing: 10) {
                        macroField("kcal", text: $kcal, tint: Theme.coral)
                        macroField("Proteína (g)", text: $protein, tint: Theme.primary)
                    }
                    HStack(spacing: 10) {
                        macroField("Carbo (g)", text: $carbs, tint: Theme.gold)
                        macroField("Gordura (g)", text: $fat, tint: Theme.azure)
                    }
                }

                // Refeição
                VStack(alignment: .leading, spacing: 6) {
                    Text("Refeição").font(.caption.weight(.semibold)).foregroundStyle(Theme.inkSoft)
                    Picker("Refeição", selection: $selectedMeal) {
                        ForEach(MealType.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                if showError {
                    Text("Preencha todos os campos antes de adicionar.")
                        .font(.caption)
                        .foregroundStyle(Theme.coral)
                }

                Button {
                    guard isValid else { showError = true; return }
                    // [revisão 06/08] `Int(porcaoG) ?? 100` era código morto
                    // perigoso: o `isValid` já garante > 0, então o 100 nunca
                    // dispararia — mas ele é exatamente o "chuta 100 g em
                    // silêncio" que este conserto existe para matar. Bastaria
                    // alguém afrouxar o isValid para o bug voltar sem sinal.
                    // Sem valor de reserva, não há para onde ele voltar.
                    guard let gramas = Int(porcaoG), gramas > 0 else {
                        showError = true; return
                    }
                    let cleanName = name.trimmingCharacters(in: .whitespaces)
                    let cleanBrand = brand.trimmingCharacters(in: .whitespaces)
                    let comMarca = cleanBrand.isEmpty ? cleanName : "\(cleanName) (\(cleanBrand))"
                    let meal = Meal(
                        type: selectedMeal,
                        // [2026-08-06] A porção passa a aparecer no nome. Este
                        // era o único caminho de registro que não dizia de
                        // quanto falava — nem no texto, nem em campo nenhum.
                        name: "\(comMarca) · \(textoDaQuantidade(gramas, unidade))",
                        // Os números digitados entram no diário INTACTOS. O
                        // arredondamento da conversão fica só no catálogo.
                        kcal: Int(kcal) ?? 0,
                        protein: Int(protein) ?? 0,
                        carbs: Int(carbs) ?? 0,
                        fat: Int(fat) ?? 0,
                        done: true
                    )
                    model.meals.append(meal)
                    // [F3] Guarda o alimento do usuário — com marca e barcode,
                    // a próxima leitura do mesmo código acha na hora.
                    // [2026-08-06] Agora CONVERTIDO para 100 g. Antes copiava o
                    // valor da porção para o campo por-100-g: uma marmita de
                    // 600 kcal voltava, na leitura seguinte, como 600 kcal/100 g.
                    model.userFoods.append(StoredFood(
                        name: cleanName,
                        brand: cleanBrand.isEmpty ? nil : cleanBrand,
                        kcalPer100:    Self.converterPara100g(Int(kcal) ?? 0,    gramasDaPorcao: gramas),
                        proteinPer100: Self.converterPara100g(Int(protein) ?? 0, gramasDaPorcao: gramas),
                        carbsPer100:   Self.converterPara100g(Int(carbs) ?? 0,   gramasDaPorcao: gramas),
                        fatPer100:     Self.converterPara100g(Int(fat) ?? 0,     gramasDaPorcao: gramas),
                        barcode: barcode,
                        // [2026-08-12] A unidade viaja COM o alimento salvo. Sem
                        // isto, o leite cadastrado em ml voltaria em grama na
                        // próxima busca — o número certo com o rótulo errado,
                        // que é a forma mais silenciosa deste bug.
                        unidade: unidade
                    ))
                    onDone()
                } label: {
                    Label("Adicionar à \(selectedMeal.rawValue)", systemImage: "checkmark")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Theme.primary)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous))
                }
            }
            .padding(20)
        }
    }

    private func macroField(_ label: String, text: Binding<String>, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption2).foregroundStyle(tint)
            TextField("0", text: text)
                .keyboardType(.numberPad)
                .padding(10)
                .background(tint.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(tint.opacity(0.3), lineWidth: 1))
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    AddFoodView().environmentObject(AppModel())
}

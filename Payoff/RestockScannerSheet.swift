import SwiftUI

struct RestockScannerSheet: View {
    @EnvironmentObject var store: POSStore
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var qtyText = "5"
    @State private var showingScanner = false
    
    var body: some View {
        NavigationStack {
            Form {
                HStack {
                    TextField("SKU or Barcode", text: $code)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    Button {
                        showingScanner = true
                    } label: {
                        Image(systemName: "barcode.viewfinder")
                            .font(.title3)
                    }
                    .buttonStyle(.borderless)
                }
                TextField("Add Qty", text: $qtyText).keyboardType(.numberPad)
                Button("Restock") {
                    if let p = store.product(matching: code), let qty = Int(qtyText), qty > 0 {
                        store.addStock(sku: p.sku, amount: qty)
                        dismiss()
                    }
                }
            }
            .navigationTitle("Quick Restock")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
            .sheet(isPresented: $showingScanner) {
                BarcodeScannerSheet(title: "Scan Restock Barcode", continuous: false) { scannedCode in
                    code = scannedCode
                }
            }
        }
    }
}
